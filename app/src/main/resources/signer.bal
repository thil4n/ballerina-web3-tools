// Copyright (c) 2018, WSO2 Inc. (http://www.wso2.org) All Rights Reserved.
//
// WSO2 Inc. licenses this file to you under the Apache License,
// Version 2.0 (the "License"); you may not use this file except
// in compliance with the License.
// You may obtain a copy of the License at
//
//    http://www.apache.org/licenses/LICENSE-2.0
//
// Unless required by applicable law or agreed to in writing,
// software distributed under the License is distributed on an
// "AS IS" BASIS, WITHOUT WARRANTIES OR CONDITIONS OF ANY
// KIND, either express or implied. See the License for the
// specific language governing permissions and limitations
// under the License.

import ballerina/crypto;
import ballerina/jballerina.java;
import ballerina/jballerina.java.arrays;
import ballerina/lang.array;

# Signs transactions in this process with a private key. The cryptography comes from Bouncy Castle.
# Load the key from a secret store or a `configurable` variable. Never write it in the source code.
public isolated class LocalSigner {
    *Signer;

    private final handle curve;
    private final handle privateKey;
    private final handle publicKey;
    private final string address;

    # Creates a signer.
    #
    # + privateKey - Private key in hexadecimal, with or without the 0x prefix
    # + return - An error if the private key is invalid
    public isolated function init(string privateKey) returns error? {
        string key = stripHexPrefix(privateKey);
        // Never include the key in an error message.
        if !key.matches(re `[0-9a-fA-F]{64}`) {
            return error("The private key must be 32 bytes in hexadecimal");
        }
        handle curveParameters = getCurveByName(java:fromString("secp256k1"));
        self.curve = newDomainParameters(curveParameters);
        handle|error keyParameters = trap newPrivateKeyParameters(toBigInteger(key), self.curve);
        if keyParameters is error {
            return error("The private key is not valid for the secp256k1 curve");
        }
        self.privateKey = keyParameters;
        self.publicKey = normalizePoint(multiplyFixedPoint(newFixedPointMultiplier(), getGenerator(self.curve),
                toBigInteger(key)));
        // The address is the last 20 bytes of the hash of the uncompressed public key, without its 0x04 prefix.
        string encoded = toHex(encodePoint(self.publicKey, false));
        self.address = "0x" + crypto:hashKeccak256(check array:fromBase16(encoded.substring(2))).toBase16()
            .substring(24);
    }

    # Returns the address of the account.
    #
    # + return - Address with the 0x prefix
    public isolated function getAddress() returns string => self.address;

    # Signs a 32-byte digest with a deterministic nonce (RFC 6979).
    #
    # + digest - Digest to sign
    # + return - The signature or an error
    public isolated function sign(byte[] digest) returns Signature|error {
        if digest.length() != 32 {
            return error("The digest must be 32 bytes");
        }
        string digestHex = digest.toBase16();
        handle signer = newEcdsaSigner(newDeterministicNonce(newSha256Digest()));
        initSigner(signer, true, self.privateKey);
        handle signature = generateSignature(signer, decodeHex(java:fromString(digestHex)));
        handle r = arrays:get(signature, 0);
        handle s = arrays:get(signature, 1);

        // Ethereum only accepts the lower of the two possible s values (EIP-2).
        handle n = getOrder(self.curve);
        handle otherS = subtract(n, s);
        if compare(s, otherS) > 0 {
            s = otherS;
        }

        // Find which of the two points with this x coordinate gives back our public key: Q = (sR - eG) / r
        string rHex = toBigIntegerHex(r).padStart(64, "0");
        handle rInverse = modInverse(r, n);
        handle u1 = mod(multiply(subtract(n, mod(toBigInteger(digestHex), n)), rInverse), n);
        handle u2 = mod(multiply(s, rInverse), n);
        foreach int yParity in 0 ... 1 {
            handle point = decodePoint(getCurve(self.curve), decodeHex(java:fromString(string `0${2 + yParity}${rHex}`)));
            handle candidate = addPoints(multiplyPoint(getGenerator(self.curve), u1), multiplyPoint(point, u2));
            if pointEquals(candidate, self.publicKey) {
                return {r: rHex, s: toBigIntegerHex(s).padStart(64, "0"), yParity};
            }
        }
        return error("Failed to sign the digest");
    }
}

isolated function toBigInteger(string hex) returns handle => newBigInteger(java:fromString(hex), 16);

isolated function toBigIntegerHex(handle value) returns string => java:toString(bigIntegerToString(value, 16)) ?: "";

isolated function toHex(handle bytes) returns string => java:toString(encodeHex(bytes)) ?: "";

isolated function newBigInteger(handle value, int radix) returns handle = @java:Constructor {
    'class: "java.math.BigInteger",
    paramTypes: ["java.lang.String", "int"]
} external;

isolated function bigIntegerToString(handle receiver, int radix) returns handle = @java:Method {
    'class: "java.math.BigInteger",
    name: "toString",
    paramTypes: ["int"]
} external;

isolated function subtract(handle receiver, handle value) returns handle = @java:Method {
    'class: "java.math.BigInteger"
} external;

isolated function multiply(handle receiver, handle value) returns handle = @java:Method {
    'class: "java.math.BigInteger"
} external;

isolated function mod(handle receiver, handle value) returns handle = @java:Method {
    'class: "java.math.BigInteger"
} external;

isolated function modInverse(handle receiver, handle value) returns handle = @java:Method {
    'class: "java.math.BigInteger"
} external;

isolated function compare(handle receiver, handle value) returns int = @java:Method {
    'class: "java.math.BigInteger",
    name: "compareTo",
    paramTypes: ["java.math.BigInteger"]
} external;

isolated function encodeHex(handle bytes) returns handle = @java:Method {
    'class: "org.bouncycastle.util.encoders.Hex",
    name: "toHexString",
    paramTypes: [{'class: "byte", dimensions: 1}]
} external;

isolated function decodeHex(handle hex) returns handle = @java:Method {
    'class: "org.bouncycastle.util.encoders.Hex",
    name: "decode",
    paramTypes: ["java.lang.String"]
} external;

isolated function getCurveByName(handle name) returns handle = @java:Method {
    'class: "org.bouncycastle.crypto.ec.CustomNamedCurves",
    name: "getByName"
} external;

isolated function newDomainParameters(handle curve) returns handle = @java:Constructor {
    'class: "org.bouncycastle.crypto.params.ECDomainParameters",
    paramTypes: ["org.bouncycastle.asn1.x9.X9ECParameters"]
} external;

isolated function getCurve(handle receiver) returns handle = @java:Method {
    'class: "org.bouncycastle.crypto.params.ECDomainParameters"
} external;

isolated function getGenerator(handle receiver) returns handle = @java:Method {
    'class: "org.bouncycastle.crypto.params.ECDomainParameters",
    name: "getG"
} external;

isolated function getOrder(handle receiver) returns handle = @java:Method {
    'class: "org.bouncycastle.crypto.params.ECDomainParameters",
    name: "getN"
} external;

isolated function newPrivateKeyParameters(handle key, handle domain) returns handle = @java:Constructor {
    'class: "org.bouncycastle.crypto.params.ECPrivateKeyParameters"
} external;

isolated function newSha256Digest() returns handle = @java:Constructor {
    'class: "org.bouncycastle.crypto.digests.SHA256Digest",
    paramTypes: []
} external;

isolated function newDeterministicNonce(handle digest) returns handle = @java:Constructor {
    'class: "org.bouncycastle.crypto.signers.HMacDSAKCalculator"
} external;

isolated function newEcdsaSigner(handle nonceCalculator) returns handle = @java:Constructor {
    'class: "org.bouncycastle.crypto.signers.ECDSASigner",
    paramTypes: ["org.bouncycastle.crypto.signers.DSAKCalculator"]
} external;

isolated function initSigner(handle receiver, boolean forSigning, handle parameters) = @java:Method {
    'class: "org.bouncycastle.crypto.signers.ECDSASigner",
    name: "init"
} external;

isolated function generateSignature(handle receiver, handle digest) returns handle = @java:Method {
    'class: "org.bouncycastle.crypto.signers.ECDSASigner"
} external;

// This multiplier does not leak the private key through its timing, unlike the general one.
isolated function newFixedPointMultiplier() returns handle = @java:Constructor {
    'class: "org.bouncycastle.math.ec.FixedPointCombMultiplier"
} external;

isolated function multiplyFixedPoint(handle receiver, handle point, handle scalar) returns handle = @java:Method {
    'class: "org.bouncycastle.math.ec.AbstractECMultiplier",
    name: "multiply"
} external;

isolated function multiplyPoint(handle receiver, handle scalar) returns handle = @java:Method {
    'class: "org.bouncycastle.math.ec.ECPoint",
    name: "multiply"
} external;

isolated function addPoints(handle receiver, handle point) returns handle = @java:Method {
    'class: "org.bouncycastle.math.ec.ECPoint",
    name: "add"
} external;

isolated function normalizePoint(handle receiver) returns handle = @java:Method {
    'class: "org.bouncycastle.math.ec.ECPoint",
    name: "normalize",
    paramTypes: []
} external;

isolated function pointEquals(handle receiver, handle point) returns boolean = @java:Method {
    'class: "org.bouncycastle.math.ec.ECPoint",
    name: "equals",
    paramTypes: ["org.bouncycastle.math.ec.ECPoint"]
} external;

isolated function encodePoint(handle receiver, boolean compressed) returns handle = @java:Method {
    'class: "org.bouncycastle.math.ec.ECPoint",
    name: "getEncoded",
    paramTypes: ["boolean"]
} external;

isolated function decodePoint(handle receiver, handle encoded) returns handle = @java:Method {
    'class: "org.bouncycastle.math.ec.ECCurve"
} external;
