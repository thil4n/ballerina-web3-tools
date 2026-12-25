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
import ballerina/test;

// A well-known key that is only used in examples. Never send funds to its account.
const TEST_KEY = "0x4646464646464646464646464646464646464646464646464646464646464646";
const TEST_ACCOUNT = "0x9d8a62f656a8d1615c1294fd71e9cfb3e4855a4f";

isolated json[] sentTransactions = [];

// A node that returns fixed values, so that the signed transactions are predictable.
isolated function handleRpc(json request, boolean supportsEip1559) returns json|error {
    string method = check request.method;
    json[] params = check request.params.ensureType();
    if method == "eth_sendRawTransaction" || method == "eth_sendTransaction" {
        lock {
            sentTransactions.push(params[0].clone());
        }
    }
    map<json> results = {
        "eth_chainId": supportsEip1559 ? "0x7a69" : "0x539",
        "eth_getTransactionCount": "0x9",
        "eth_estimateGas": "0xc350",
        "eth_getBlockByNumber": supportsEip1559 ? {"baseFeePerGas": "0x3b9aca00"} : {},
        "eth_gasPrice": "0x4a817c800",
        "eth_sendRawTransaction": "0xabc",
        "eth_sendTransaction": "0xabc"
    };
    if results.hasKey(method) {
        return {"jsonrpc": "2.0", "id": 1, "result": results[method]};
    }
    return {"jsonrpc": "2.0", "id": 1, "error": {"code": -32601, "message": "method not found"}};
}

service / on new http:Listener(19545) {
    isolated resource function post modern(@http:Payload json request) returns json|error => handleRpc(request, true);

    isolated resource function post legacy(@http:Payload json request) returns json|error => handleRpc(request, false);

    isolated resource function post broken() returns http:BadGateway => {body: "upstream failed"};
}

isolated function takeSentTransaction() returns json {
    lock {
        return sentTransactions.pop().clone();
    }
}

@test:Config
function testSign() returns error? {
    LocalSigner signer = check new (TEST_KEY);
    test:assertEquals(signer.getAddress(), TEST_ACCOUNT);
    test:assertEquals(check signer.sign(crypto:hashKeccak256("hello".toBytes())), <Signature>{
        r: "bb8cd76becb20512f2146e9951df1db177dfcb608eaff0a4b1f9971fc7c5eaf2",
        s: "0c914f267446678673e521309e7f3c5b60f095c321b12ab5cdf30a176df8cdb4",
        yParity: 0
    });
    // A digest that starts with zeros
    test:assertEquals(check signer.sign(check array:fromBase16("5".padStart(64, "0"))), <Signature>{
        r: "d4d885fb54f95205545b3e2077e25762e64a4557ffd476beb7857b912a3acf7d",
        s: "344f17a4bb13ca078a3b1088867a0927551db075484c6dbadd1091e16452d88e",
        yParity: 0
    });
    test:assertTrue(signer.sign([1, 2, 3]) is error);
}

@test:Config
function testInvalidKeys() {
    foreach string key in ["", "0x1234", "".padEnd(64, "0"), "".padEnd(64, "f"), "".padEnd(64, "x")] {
        LocalSigner|error signer = new (key);
        test:assertTrue(signer is error);
        if signer is error && key != "" {
            test:assertFalse(signer.toString().includes(key), "The error must not contain the key");
        }
    }
}

@test:Config
function testSignedTransactions() returns error? {
    foreach [string, string] [path, expected] in [["modern", EIP1559_TRANSACTION], ["legacy", LEGACY_TRANSACTION]] {
        Web3 web3 = check new ("http://localhost:19545/" + path, ACCOUNT);
        web3.setSigner(check new LocalSigner(TEST_KEY));
        string hash = check web3->/store.post(42, {value: 1e18});
        test:assertEquals(hash, "0xabc");
        test:assertEquals(takeSentTransaction(), expected);
    }
}

@test:Config {dependsOn: [testSignedTransactions]}
function testTransactionSignedByNode() returns error? {
    Web3 web3 = check new ("http://localhost:19545/modern", ACCOUNT);
    string|error result = web3->/store.post(42);
    test:assertTrue(result is error && result.message().includes("setSender"));

    check web3.setSender(TEST_ACCOUNT);
    _ = check web3->/store.post(42, {gasLimit: 50000});
    test:assertEquals(takeSentTransaction(), {
        "from": TEST_ACCOUNT,
        "to": ACCOUNT.toLowerAscii(),
        "data": "0x6057361d" + word("2a"),
        "value": "0x0",
        "gas": "0xc350"
    });
}

@test:Config
function testNodeErrors() returns error? {
    Web3 web3 = check new ("http://localhost:19545/modern", ACCOUNT);
    int|error blockNumber = web3.getBlockNumber();
    test:assertTrue(blockNumber is RpcError && blockNumber.detail().code == -32601);

    Web3 broken = check new ("http://localhost:19545/broken", ACCOUNT);
    blockNumber = broken.getBlockNumber();
    test:assertTrue(blockNumber is error && blockNumber.message().includes("502"));
}
