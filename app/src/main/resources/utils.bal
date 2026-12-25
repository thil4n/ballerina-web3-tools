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
import ballerina/http;
import ballerina/lang.array;

# A whole number of any size. Use a string, decimal ("115792...") or hexadecimal ("0xff..."), for values
# that have more than the 34 significant digits a `decimal` can hold.
public type Integer int|decimal|string;

# Describes one value in the Solidity ABI.
#
# + name - Name of the value. Used as the field name inside tuples
# + 'type - Solidity type, for example `uint256`, `string[]` or `tuple`
# + components - Members of the tuple, when the type is a tuple or an array of tuples
public type AbiParameter record {|
    string name = "";
    string 'type;
    AbiParameter[] components = [];
|};

# Optional settings for a transaction. Anything left out is chosen by the node or estimated.
#
# + value - Amount of Wei to send. Only payable functions accept it
# + gasLimit - Maximum gas the transaction can use
# + maxFeePerGas - Maximum total fee per gas, in Wei
# + maxPriorityFeePerGas - Maximum tip per gas, in Wei
# + nonce - Transaction nonce
public type TransactionOptions record {|
    Integer value = 0;
    int gasLimit?;
    int maxFeePerGas?;
    int maxPriorityFeePerGas?;
    int nonce?;
|};

# A secp256k1 signature.
#
# + r - The r value in hexadecimal, without the 0x prefix
# + s - The s value in hexadecimal, without the 0x prefix. Must be in the lower half of the curve order
# + yParity - Parity of the y coordinate of the ephemeral key, 0 or 1
public type Signature record {|
    string r;
    string s;
    int yParity;
|};

# Signs transactions on behalf of an account. Implement this to use a KMS, an HSM or a wallet service.
public type Signer isolated object {

    # Returns the address of the account.
    #
    # + return - Address with the 0x prefix
    public isolated function getAddress() returns string;

    # Signs a 32-byte digest.
    #
    # + digest - Digest to sign, as is, without hashing it again
    # + return - The signature or an error
    public isolated function sign(byte[] digest) returns Signature|error;
};

# Details of an error returned by the Ethereum node.
#
# + code - JSON-RPC error code
# + data - Additional data, such as the encoded revert reason
# + reason - Decoded revert reason, when the contract gave one
public type RpcErrorDetail record {|
    int code;
    json data = ();
    string? reason = ();
|};

# An error returned by the Ethereum node.
public type RpcError distinct error<RpcErrorDetail>;

// ---------------------------------------------------------------------------------------------------------------------
// ABI encoding
// ---------------------------------------------------------------------------------------------------------------------

# Encodes values according to the Solidity ABI specification.
#
# + parameters - Types of the values
# + values - Values to encode, in the same order as the types
# + return - Encoded values in hexadecimal without the 0x prefix, or an error if a value does not fit its type
public isolated function encodeParameters(AbiParameter[] parameters, anydata[] values) returns string|error {
    if parameters.length() != values.length() {
        return error(string `Expected ${parameters.length()} values to encode, but found ${values.length()}`);
    }

    int headSize = 0;
    foreach AbiParameter param in parameters {
        headSize += check getHeadSize(param);
    }

    // Static values are stored in the head. Dynamic values are stored in the tail and the head holds their offset.
    string head = "";
    string tail = "";
    foreach int i in 0 ..< parameters.length() {
        AbiParameter param = parameters[i];
        string|error encoded = encodeValue(param, values[i]);
        if encoded is error {
            string label = param.name == "" ? string `at position ${i}` : string `'${param.name}'`;
            return error(string `Invalid ${param.'type} value ${label}: ${encoded.message()}`, encoded);
        }
        if check isDynamicType(param) {
            head += toWord(headSize + tail.length() / 2);
            tail += encoded;
        } else {
            head += encoded;
        }
    }
    return head + tail;
}

isolated function encodeValue(AbiParameter param, anydata value) returns string|error {
    string abiType = param.'type;

    if abiType.endsWith("]") {
        if value !is anydata[] {
            return error("expected an array");
        }
        [AbiParameter, int?] [element, size] = check parseArrayType(param);
        if size is int && size != value.length() {
            return error(string `expected ${size} elements, but found ${value.length()}`);
        }
        AbiParameter[] elements = from int _ in 0 ..< value.length()
            select element;
        string encoded = check encodeParameters(elements, value);
        return size is int ? encoded : toWord(value.length()) + encoded;
    }

    if abiType == "tuple" {
        if value !is map<anydata> {
            return error("expected a record");
        }
        anydata[] members = [];
        foreach AbiParameter component in param.components {
            if !value.hasKey(component.name) {
                return error(string `field '${component.name}' is missing`);
            }
            members.push(value[component.name]);
        }
        return encodeParameters(param.components, members);
    }

    if abiType == "string" {
        if value !is string {
            return error("expected a string");
        }
        return encodeBytes(value.toBytes());
    }

    if abiType == "bytes" {
        if value !is byte[] {
            return error("expected a byte array");
        }
        return encodeBytes(value);
    }

    if abiType.startsWith("bytes") {
        int size = check int:fromString(abiType.substring(5));
        if value !is byte[] || value.length() != size {
            return error(string `expected a byte array of length ${size}`);
        }
        return padRight(value.toBase16());
    }

    if abiType == "bool" {
        if value !is boolean {
            return error("expected a boolean");
        }
        return toWord(value ? 1 : 0);
    }

    if abiType == "address" {
        if value !is string {
            return error("expected an address");
        }
        return (check normalizeAddress(value)).substring(2).padStart(64, "0");
    }

    if abiType.startsWith("uint") || abiType.startsWith("int") {
        if value !is Integer {
            return error("expected a whole number");
        }
        return encodeInteger(abiType, value);
    }

    return error(string `unsupported type ${abiType}`);
}

isolated function encodeBytes(byte[] value) returns string =>
    toWord(value.length()) + padRight(value.toBase16());

isolated function encodeInteger(string abiType, Integer value) returns string|error {
    boolean signed = abiType.startsWith("int");
    int bits = check getIntegerBits(abiType);
    [boolean, string] [negative, magnitude] = check integerToHex(value);

    if !negative {
        if getBitLength(magnitude) > (signed ? bits - 1 : bits) {
            return error(string `the number is too large for ${abiType}`);
        }
        return magnitude.padStart(64, "0");
    }
    if !signed {
        return error("the number must not be negative");
    }
    // Two's complement: -n is the inverse of (n - 1).
    string decremented = decrementHex(magnitude);
    if getBitLength(decremented) > bits - 1 {
        return error(string `the number is too small for ${abiType}`);
    }
    return invertHex(decremented.padStart(64, "0"));
}

// ---------------------------------------------------------------------------------------------------------------------
// ABI decoding
// ---------------------------------------------------------------------------------------------------------------------

# Decodes values according to the Solidity ABI specification.
# Tuples are returned as maps, and integers that may not fit in an `int` are returned as decimals.
#
# + parameters - Types of the values
# + data - Encoded values in hexadecimal
# + wideIntegersAsString - Return integers that may not fit in an `int` as strings instead of decimals
# + return - Decoded values, or an error if the data is malformed
public isolated function decodeParameters(AbiParameter[] parameters, string data,
        boolean wideIntegersAsString = false) returns anydata[]|error {
    string hex = stripHexPrefix(data).toLowerAscii();
    if hex.length() == 0 && parameters.length() > 0 {
        return error("The contract returned no data. Check that the contract address and the network are correct");
    }
    return decodeSequence(parameters, hex, 0, wideIntegersAsString);
}

// Positions are measured in hexadecimal characters, where one byte takes two characters.
isolated function decodeSequence(AbiParameter[] parameters, string data, int base, boolean asString)
        returns anydata[]|error {
    anydata[] values = [];
    int position = base;
    foreach AbiParameter param in parameters {
        int valuePosition = position;
        if check isDynamicType(param) {
            valuePosition = base + 2 * check readLength(data, position);
        }
        values.push(check decodeValue(param, data, valuePosition, asString));
        position += 2 * check getHeadSize(param);
    }
    return values;
}

isolated function decodeValue(AbiParameter param, string data, int position, boolean asString)
        returns anydata|error {
    string abiType = param.'type;

    if abiType.endsWith("]") {
        [AbiParameter, int?] [element, size] = check parseArrayType(param);
        int begin = position;
        int length;
        if size is int {
            length = size;
        } else {
            length = check readLength(data, position);
            begin += 64;
        }
        // Reject impossible lengths before allocating anything.
        if length * 2 * check getHeadSize(element) > data.length() - begin {
            return error("Malformed ABI data: an array is longer than the data");
        }
        AbiParameter[] elements = from int _ in 0 ..< length
            select element;
        return decodeSequence(elements, data, begin, asString);
    }

    if abiType == "tuple" {
        anydata[] members = check decodeSequence(param.components, data, position, asString);
        map<anydata> result = {};
        foreach int i in 0 ..< members.length() {
            result[param.components[i].name] = members[i];
        }
        return result;
    }

    if abiType == "string" {
        return string:fromBytes(check readBytes(data, position));
    }

    if abiType == "bytes" {
        return readBytes(data, position);
    }

    string word = check readWord(data, position);

    if abiType.startsWith("bytes") {
        int size = check int:fromString(abiType.substring(5));
        return array:fromBase16(word.substring(0, size * 2));
    }

    if abiType == "bool" {
        return stripLeadingZeros(word) != "";
    }

    if abiType == "address" {
        return "0x" + word.substring(24);
    }

    if abiType.startsWith("uint") || abiType.startsWith("int") {
        return decodeInteger(abiType, word, asString);
    }

    return error(string `Unsupported type ${abiType}`);
}

isolated function decodeInteger(string abiType, string word, boolean asString) returns anydata|error {
    boolean signed = abiType.startsWith("int");
    int bits = check getIntegerBits(abiType);
    boolean negative = signed && check int:fromHexString(word.substring(0, 1)) >= 8;
    string digits = negative ? "-" + check hexToDigits(invertHex(word), 1) : check hexToDigits(word);

    if bits < 64 || (signed && bits == 64) {
        return int:fromString(digits);
    }
    return asString ? digits : digitsToDecimal(digits);
}

isolated function readWord(string data, int position) returns string|error {
    if position < 0 || position + 64 > data.length() {
        return error("Malformed ABI data: the data ended unexpectedly");
    }
    return data.substring(position, position + 64);
}

// Reads an offset or a length. Real ones are always far smaller than 2^31.
isolated function readLength(string data, int position) returns int|error {
    string word = stripLeadingZeros(check readWord(data, position));
    if getBitLength(word) > 31 {
        return error("Malformed ABI data: an offset or a length is out of range");
    }
    return word == "" ? 0 : int:fromHexString(word);
}

isolated function readBytes(string data, int position) returns byte[]|error {
    int length = check readLength(data, position);
    int begin = position + 64;
    if begin + length * 2 > data.length() {
        return error("Malformed ABI data: the data ended unexpectedly");
    }
    return array:fromBase16(data.substring(begin, begin + length * 2));
}

// ---------------------------------------------------------------------------------------------------------------------
// ABI types
// ---------------------------------------------------------------------------------------------------------------------

// Splits `T[]` or `T[n]` into the element type and the size.
isolated function parseArrayType(AbiParameter param) returns [AbiParameter, int?]|error {
    string abiType = param.'type;
    int? bracket = abiType.lastIndexOf("[");
    if bracket is () {
        return error(string `Invalid array type ${abiType}`);
    }
    AbiParameter element = {'type: abiType.substring(0, bracket), components: param.components};
    string size = abiType.substring(bracket + 1, abiType.length() - 1);
    return [element, size == "" ? () : check int:fromString(size)];
}

isolated function isDynamicType(AbiParameter param) returns boolean|error {
    string abiType = param.'type;
    if abiType.endsWith("]") {
        [AbiParameter, int?] [element, size] = check parseArrayType(param);
        return size is () || check isDynamicType(element);
    }
    if abiType == "tuple" {
        foreach AbiParameter component in param.components {
            if check isDynamicType(component) {
                return true;
            }
        }
        return false;
    }
    return abiType == "string" || abiType == "bytes";
}

// Number of bytes the value takes in the head.
isolated function getHeadSize(AbiParameter param) returns int|error {
    if check isDynamicType(param) {
        return 32;
    }
    if param.'type.endsWith("]") {
        [AbiParameter, int?] [element, size] = check parseArrayType(param);
        return (size ?: 0) * check getHeadSize(element);
    }
    if param.'type == "tuple" {
        int size = 0;
        foreach AbiParameter component in param.components {
            size += check getHeadSize(component);
        }
        return size;
    }
    return 32;
}

isolated function getIntegerBits(string abiType) returns int|error {
    string bits = abiType.substring(abiType.startsWith("uint") ? 4 : 3);
    return bits == "" ? 256 : int:fromString(bits);
}

// ---------------------------------------------------------------------------------------------------------------------
// Numbers and hexadecimal
// ---------------------------------------------------------------------------------------------------------------------

# Converts a hexadecimal number to a decimal.
#
# + hex - Hexadecimal number, with or without the 0x prefix
# + return - The number, or an error if it is invalid or cannot be represented exactly
public isolated function hexToDecimal(string hex) returns decimal|error =>
    digitsToDecimal(check hexToDigits(stripHexPrefix(hex)));

// Converts a hexadecimal number of any size to decimal digits, and adds `increment` to it.
isolated function hexToDigits(string hex, int increment = 0) returns string|error {
    if !hex.matches(re `[0-9a-fA-F]*`) {
        return error("Invalid hexadecimal number");
    }
    // Limbs in base 10^9, least significant first. Seven hexadecimal digits are added at a time.
    int[] limbs = [0];
    string padded = hex.padStart((hex.length() + 6) / 7 * 7, "0");
    int chunks = padded.length() / 7;
    foreach int i in 0 ..< chunks {
        int carry = check int:fromHexString(padded.substring(i * 7, i * 7 + 7));
        if i == chunks - 1 {
            carry += increment;
        }
        foreach int j in 0 ..< limbs.length() {
            int total = limbs[j] * 268435456 + carry;
            limbs[j] = total % 1000000000;
            carry = total / 1000000000;
        }
        if carry > 0 {
            limbs.push(carry);
        }
    }
    string digits = "";
    foreach int limb in limbs {
        digits = limb.toString().padStart(9, "0") + digits;
    }
    digits = stripLeadingZeros(digits);
    return digits == "" ? "0" : digits;
}

isolated function digitsToHex(string digits) returns string|error {
    // Limbs in base 2^32, least significant first. Nine decimal digits are added at a time.
    int[] limbs = [0];
    string padded = digits.padStart((digits.length() + 8) / 9 * 9, "0");
    foreach int i in 0 ..< padded.length() / 9 {
        int carry = check int:fromString(padded.substring(i * 9, i * 9 + 9));
        foreach int j in 0 ..< limbs.length() {
            int total = limbs[j] * 1000000000 + carry;
            limbs[j] = total % 4294967296;
            carry = total / 4294967296;
        }
        if carry > 0 {
            limbs.push(carry);
        }
    }
    string hex = "";
    foreach int limb in limbs {
        hex = limb.toHexString().padStart(8, "0") + hex;
    }
    return stripLeadingZeros(hex);
}

// A decimal holds 34 significant digits. Fail instead of silently rounding.
isolated function digitsToDecimal(string digits) returns decimal|error {
    string significant = re `^-?0*|0+$`.replaceAll(digits, "");
    if significant.length() > 34 {
        return error(string `The number ${digits} cannot be represented exactly as a decimal. `
            + "Generate the client with '--wide-integers string' to receive large numbers as strings");
    }
    return decimal:fromString(digits);
}

// Returns whether the number is negative, and its magnitude in hexadecimal without leading zeros. Zero is "".
isolated function integerToHex(Integer value) returns [boolean, string]|error {
    string text = value.toString();
    if value is string && (text.startsWith("0x") || text.startsWith("0X")) {
        string hex = text.substring(2);
        if !hex.matches(re `[0-9a-fA-F]+`) {
            return error("the text is not a whole number");
        }
        return [false, stripLeadingZeros(hex.toLowerAscii())];
    }
    boolean negative = text.startsWith("-");
    string digits = negative ? text.substring(1) : text;
    if value is decimal {
        digits = check expandDecimal(digits);
    }
    if !digits.matches(re `[0-9]+`) {
        return error("the text is not a whole number");
    }
    digits = stripLeadingZeros(digits);
    if digits.length() > 78 {
        return error("the number is too large");
    }
    string hex = check digitsToHex(digits);
    return [negative && hex != "", hex];
}

// Converts the text of a decimal such as "1.5E+3" to plain digits such as "1500".
isolated function expandDecimal(string text) returns string|error {
    string mantissa = text.toUpperAscii();
    int exponent = 0;
    int? exponentIndex = mantissa.indexOf("E");
    if exponentIndex is int {
        string exponentText = mantissa.substring(exponentIndex + 1);
        exponent = check int:fromString(exponentText.startsWith("+") ? exponentText.substring(1) : exponentText);
        mantissa = mantissa.substring(0, exponentIndex);
    }
    int? point = mantissa.indexOf(".");
    string digits = mantissa;
    if point is int {
        digits = mantissa.substring(0, point) + mantissa.substring(point + 1);
        exponent -= mantissa.length() - point - 1;
    }
    if stripLeadingZeros(digits) == "" {
        return "0";
    }
    if exponent > 78 {
        return error("the number is too large");
    }
    if exponent >= 0 {
        return digits + "".padEnd(exponent, "0");
    }
    int wholeLength = int:max(digits.length() + exponent, 0);
    if stripLeadingZeros(digits.substring(wholeLength)) != "" {
        return error("the number must not have a fraction");
    }
    return digits.substring(0, wholeLength);
}

isolated function toWord(int value) returns string => value.toHexString().padStart(64, "0");

isolated function padRight(string hex) returns string => hex.padEnd((hex.length() + 63) / 64 * 64, "0");

isolated function stripHexPrefix(string hex) returns string =>
    hex.startsWith("0x") || hex.startsWith("0X") ? hex.substring(2) : hex;

isolated function stripLeadingZeros(string digits) returns string => re `^0+`.replace(digits, "");

isolated function getBitLength(string hex) returns int {
    string digits = stripLeadingZeros(hex);
    if digits == "" {
        return 0;
    }
    string first = digits.substring(0, 1);
    int firstBits = first == "1" ? 1 : (first == "2" || first == "3" ? 2 : ("4567".includes(first) ? 3 : 4));
    return (digits.length() - 1) * 4 + firstBits;
}

isolated function invertHex(string hex) returns string {
    string inverted = "";
    foreach string:Char digit in hex {
        inverted += "fedcba9876543210".substring(hexDigitValue(digit), hexDigitValue(digit) + 1);
    }
    return inverted;
}

// Subtracts one from a hexadecimal number greater than zero.
isolated function decrementHex(string hex) returns string {
    string prefix = re `0+$`.replace(hex, "");
    int last = prefix.length() - 1;
    int digit = hexDigitValue(<string:Char>prefix.substring(last));
    return prefix.substring(0, last) + "0123456789abcdef".substring(digit - 1, digit)
        + "".padEnd(hex.length() - prefix.length(), "f");
}

isolated function hexDigitValue(string:Char digit) returns int =>
    "0123456789abcdef".indexOf(digit.toLowerAscii()) ?: 0;

isolated function normalizeAddress(string address) returns string|error {
    if !address.matches(re `0x[0-9a-fA-F]{40}`) {
        return error(string `'${address}' is not a valid Ethereum address`);
    }
    return address.toLowerAscii();
}

// ---------------------------------------------------------------------------------------------------------------------
// JSON-RPC
// ---------------------------------------------------------------------------------------------------------------------

isolated function callRpc(http:Client rpcClient, string method, json[] params = []) returns json|error {
    http:Response response = check rpcClient->post("", {jsonrpc: "2.0", method, params, id: 1});
    json|error payload = response.getJsonPayload();
    if payload !is map<json> {
        return error(string `${method} failed: the node returned HTTP status ${response.statusCode} `
            + "without a JSON-RPC response");
    }
    json rpcError = payload["error"];
    if rpcError is map<json> {
        json code = rpcError["code"];
        json data = rpcError["data"];
        string? reason = decodeRevertReason(data);
        string message = rpcError["message"].toString();
        if reason is string && !message.includes(reason) {
            message += ": " + reason;
        }
        return error RpcError(string `${method} failed: ${message}`, code = code is int ? code : 0, data = data,
            reason = reason);
    }
    if !payload.hasKey("result") {
        return error(string `${method} failed: the node returned an invalid JSON-RPC response`);
    }
    return payload["result"];
}

// Decodes the built-in Error(string) and Panic(uint256) errors.
isolated function decodeRevertReason(json data) returns string? {
    if data is map<json> {
        return decodeRevertReason(data["data"]);
    }
    if data !is string || data.length() < 10 {
        return ();
    }
    string selector = data.substring(0, 10);
    if selector == "0x08c379a0" {
        anydata[]|error values = decodeParameters([{'type: "string"}], data.substring(10));
        return values is error ? () : values[0].toString();
    }
    if selector == "0x4e487b71" {
        return "Panic(0x" + stripLeadingZeros(data.substring(10)) + ")";
    }
    return ();
}

isolated function callRpcForString(http:Client rpcClient, string method, json[] params = []) returns string|error {
    json result = check callRpc(rpcClient, method, params);
    return result is string ? result : error(string `${method} failed: the node returned an unexpected result`);
}

isolated function callRpcForInt(http:Client rpcClient, string method, json[] params = []) returns int|error =>
    int:fromHexString(stripHexPrefix(check callRpcForString(rpcClient, method, params)));

isolated function callContract(http:Client rpcClient, string 'from, string to, string data) returns string|error {
    map<json> call = {to, data};
    if 'from != "" {
        call["from"] = 'from;
    }
    return callRpcForString(rpcClient, "eth_call", [call, "latest"]);
}

// ---------------------------------------------------------------------------------------------------------------------
// Transactions
// ---------------------------------------------------------------------------------------------------------------------

// Sends a transaction and returns its hash. Without a signer, the node signs it with an account it manages.
isolated function sendTransaction(http:Client rpcClient, Signer? signer, string sender, string to, string data,
        TransactionOptions options) returns string|error {
    [boolean, string] [negative, value] = check integerToHex(options.value);
    if negative || getBitLength(value) > 256 {
        return error("The transaction value must be between 0 and 2^256 - 1");
    }
    string 'from = signer is () ? sender : signer.getAddress();
    if 'from == "" {
        return error("Call setSender or setSigner before sending a transaction");
    }

    map<json> txn = {'from, to, data, value: "0x" + (value == "" ? "0" : value)};
    if signer is () {
        addQuantity(txn, "gas", options?.gasLimit);
        addQuantity(txn, "maxFeePerGas", options?.maxFeePerGas);
        addQuantity(txn, "maxPriorityFeePerGas", options?.maxPriorityFeePerGas);
        addQuantity(txn, "nonce", options?.nonce);
        return callRpcForString(rpcClient, "eth_sendTransaction", [txn]);
    }

    int chainId = check callRpcForInt(rpcClient, "eth_chainId");
    int nonce = options?.nonce ?: check callRpcForInt(rpcClient, "eth_getTransactionCount", ['from, "pending"]);
    // Leave some room, because the state can change before the transaction is included in a block.
    int gasLimit = options?.gasLimit ?: check callRpcForInt(rpcClient, "eth_estimateGas", [txn]) * 6 / 5;

    json block = check callRpc(rpcClient, "eth_getBlockByNumber", ["latest", false]);
    json baseFee = block is map<json> ? block["baseFeePerGas"] : ();
    string[] target = [encodeRlpString(stripHexPrefix(to)), encodeRlpInteger(value),
        encodeRlpString(stripHexPrefix(data))];

    string signed;
    if baseFee is string {
        // EIP-1559 transaction
        int priorityFee = check getPriorityFee(rpcClient, options);
        int maxFee = options?.maxFeePerGas ?: 2 * check int:fromHexString(stripHexPrefix(baseFee)) + priorityFee;
        if options?.maxPriorityFeePerGas is () {
            priorityFee = int:min(priorityFee, maxFee);
        }
        string[] fields = [encodeRlpInt(chainId), encodeRlpInt(nonce), encodeRlpInt(priorityFee),
            encodeRlpInt(maxFee), encodeRlpInt(gasLimit), ...target, encodeRlpList([])];
        Signature signature = check signTransaction(signer, "02" + encodeRlpList(fields));
        signed = "02" + encodeRlpList([...fields, encodeRlpInt(signature.yParity), encodeRlpInteger(signature.r),
            encodeRlpInteger(signature.s)]);
    } else {
        // Legacy transaction with replay protection (EIP-155), for networks without EIP-1559
        int gasPrice = options?.maxFeePerGas ?: check callRpcForInt(rpcClient, "eth_gasPrice");
        string[] fields = [encodeRlpInt(nonce), encodeRlpInt(gasPrice), encodeRlpInt(gasLimit), ...target];
        Signature signature = check signTransaction(signer, encodeRlpList([...fields, encodeRlpInt(chainId),
            encodeRlpInt(0), encodeRlpInt(0)]));
        signed = encodeRlpList([...fields, encodeRlpInt(chainId * 2 + 35 + signature.yParity),
            encodeRlpInteger(signature.r), encodeRlpInteger(signature.s)]);
    }
    return callRpcForString(rpcClient, "eth_sendRawTransaction", ["0x" + signed]);
}

isolated function addQuantity(map<json> txn, string name, int? quantity) {
    if quantity is int {
        txn[name] = "0x" + quantity.toHexString();
    }
}

isolated function getPriorityFee(http:Client rpcClient, TransactionOptions options) returns int|error {
    int? priorityFee = options?.maxPriorityFeePerGas;
    if priorityFee is int {
        return priorityFee;
    }
    int|error suggested = callRpcForInt(rpcClient, "eth_maxPriorityFeePerGas");
    // Not every node supports this method. Use 1 gwei in that case.
    return suggested is RpcError ? 1000000000 : suggested;
}

isolated function signTransaction(Signer signer, string payload) returns Signature|error =>
    signer.sign(crypto:hashKeccak256(check array:fromBase16(payload)));

isolated function encodeRlpInt(int value) returns string => encodeRlpInteger(value.toHexString());

// RLP integers have no leading zeros, and zero is the empty string.
isolated function encodeRlpInteger(string hex) returns string {
    string digits = stripLeadingZeros(hex);
    return encodeRlpString(digits.length() % 2 == 0 ? digits : "0" + digits);
}

isolated function encodeRlpString(string hex) returns string {
    if hex.length() == 2 && hexDigitValue(<string:Char>hex.substring(0, 1)) < 8 {
        return hex;
    }
    return encodeRlpLength(hex.length() / 2, 128) + hex;
}

isolated function encodeRlpList(string[] items) returns string {
    string content = string:'join("", ...items);
    return encodeRlpLength(content.length() / 2, 192) + content;
}

isolated function encodeRlpLength(int length, int offset) returns string {
    if length < 56 {
        return (offset + length).toHexString();
    }
    string hex = length.toHexString();
    string size = hex.length() % 2 == 0 ? hex : "0" + hex;
    return (offset + 55 + size.length() / 2).toHexString() + size;
}
