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

import ballerina/lang.array;
import ballerina/test;

const ACCOUNT = "0x5B38Da6a701c568545dCfcB03FcB875f56beddC4";
const MAX_UINT256 = "115792089237316195423570985008687907853269984665640564039457584007913129639935";
const MIN_INT256 = "-57896044618658097711785492504343953926634992332820282019728792003956564819968";

final byte[] & readonly hash = check array:fromBase16("abababababababababababababababababababababababababababababababab").cloneReadOnly();

isolated function types(string... names) returns AbiParameter[] => from string name in names
    select {'type: name};

isolated function repeat(string text, int count) returns string =>
    string:'join("", ...from int _ in 0 ..< count select text);

isolated function word(string hex) returns string => hex.padStart(64, "0");

type Vector record {|
    AbiParameter[] types;
    anydata[] values;
    string encoded;
    anydata[] decoded;
|};

function vectors() returns map<[Vector]> {
    AbiParameter[] tuples = [
        {
            'type: "tuple[]",
            components: [
                {name: "id", 'type: "uint256"},
                {name: "name", 'type: "string"},
                {
                    name: "inner",
                    'type: "tuple",
                    components: [{name: "ok", 'type: "bool"}, {name: "hashes", 'type: "bytes32[]"}]
                }
            ]
        },
        {'type: "tuple", components: [{name: "a", 'type: "uint64"}, {name: "b", 'type: "bool"}]}
    ];
    anydata[] tupleValues = [
        [
            {id: 7d, name: "seven", inner: {ok: true, hashes: [hash]}},
            {id: 8d, name: "", inner: {ok: false, hashes: []}}
        ],
        {a: 18446744073709551615d, b: true}
    ];
    anydata[] arrays = [[1d, 2d, 3d], ["a", "", "ccc"], [[1, 2], [3, 4]], [ACCOUNT.toLowerAscii(), ACCOUNT.toLowerAscii()]];
    anydata[] dynamic = ["Hello, wörld! This string is longer than 32 bytes.", 42d, <byte[]>[1, 2, 3]];
    return {
        "fixed": [{
            types: types("address", "bool", "bytes4"),
            values: [ACCOUNT, true, <byte[]>[0x80, 0xac, 0x58, 0xcd]],
            encoded: FIXED_VECTOR,
            decoded: [ACCOUNT.toLowerAscii(), true, <byte[]>[0x80, 0xac, 0x58, 0xcd]]
        }],
        "dynamic": [{types: types("string", "uint256", "bytes"), values: dynamic, encoded: DYNAMIC_VECTOR, decoded: dynamic}],
        "arrays": [{
            types: types("uint256[]", "string[]", "uint8[2][]", "address[2]"),
            values: arrays,
            encoded: ARRAYS_VECTOR,
            decoded: arrays
        }],
        "tuples": [{types: tuples, values: tupleValues, encoded: TUPLES_VECTOR, decoded: tupleValues}],
        "empty": [{
            types: types("string", "bytes", "uint256[]"),
            values: ["", <byte[]>[], []],
            encoded: EMPTY_VECTOR,
            decoded: ["", <byte[]>[], []]
        }]
    };
}

@test:Config {dataProvider: vectors}
function testCodec(Vector vector) returns error? {
    test:assertEquals(check encodeParameters(vector.types, vector.values), vector.encoded);
    test:assertEquals(check decodeParameters(vector.types, "0x" + vector.encoded), vector.decoded);
}

@test:Config
function testIntegerCodec() returns error? {
    AbiParameter[] abiTypes = types("uint256", "int256", "uint8", "int8", "int256", "int128");
    anydata[] values = [MAX_UINT256, -1, 255, -128, MIN_INT256, -1000000000000000000000d];
    test:assertEquals(check encodeParameters(abiTypes, values), INTS_VECTOR);
    test:assertEquals(check decodeParameters(abiTypes, INTS_VECTOR, true),
            [MAX_UINT256, "-1", 255, -128, MIN_INT256, "-1000000000000000000000"]);
}

@test:Config
function testLargeNumbersAreNotRounded() returns error? {
    // 10,000 Ether in Wei does not fit in an int.
    test:assertEquals(check hexToDecimal("0x21e19e0c9bab2400000"), 10000000000000000000000d);
    anydata[]|error result = decodeParameters(types("uint256"), "".padEnd(64, "f"));
    test:assertTrue(result is error && result.message().includes("--wide-integers string"));
}

function integers() returns [string, Integer, string][] => [
    ["uint256", 0, ""],
    ["uint256", "0xff", "ff"],
    ["uint256", "007", "7"],
    ["uint256", 1e18, "de0b6b3a7640000"],
    ["uint256", 1.50e3, "5dc"],
    ["uint256", 42.00, "2a"],
    ["uint256", -0.0, ""],
    ["uint8", 255, "ff"],
    ["int8", 127, "7f"],
    ["int64", int:MAX_VALUE, "7fffffffffffffff"]
];

@test:Config {dataProvider: integers}
function testEncodeInteger(string abiType, Integer value, string expected) returns error? {
    test:assertEquals(check encodeParameters(types(abiType), [value]), word(expected));
}

@test:Config
function testMinimumInt() returns error? {
    string encoded = check encodeParameters(types("int64"), [int:MIN_VALUE]);
    test:assertEquals(encoded, "8000000000000000".padStart(64, "f"));
    test:assertEquals(check decodeParameters(types("int64"), encoded), [int:MIN_VALUE]);
}

function invalidValues() returns [string, anydata][] => [
    ["uint8", 256],
    ["uint8", -1],
    ["int8", 128],
    ["int8", -129],
    ["uint256", 1.5],
    ["uint256", 1e80],
    ["uint256", "abc"],
    ["uint256", ""],
    ["uint256", "0x"],
    ["uint256", "115792089237316195423570985008687907853269984665640564039457584007913129639936"],
    ["address", "0x1234"],
    ["bytes4", <byte[]>[1, 2]],
    ["uint8[2]", [1]],
    ["bool", "true"],
    ["function", "x"]
];

@test:Config {dataProvider: invalidValues}
function testInvalidValuesAreRejected(string abiType, anydata value) {
    test:assertTrue(encodeParameters(types(abiType), [value]) is error);
}

function malformedData() returns [string, string][] => [
    ["uint256", "0x"],
    ["uint256", "0x1234"],
    // The offset points past the end of the data.
    ["string", word("ff")],
    // The offset, the string length and the array length are impossible.
    ["string", "".padEnd(64, "f")],
    ["string", word("20") + word("ffff")],
    ["uint256[]", word("20") + word("7fffffff")]
];

@test:Config {dataProvider: malformedData}
function testMalformedDataIsRejected(string abiType, string data) {
    test:assertTrue(decodeParameters(types(abiType), data) is error);
}

@test:Config
function testRevertReason() returns error? {
    string encoded = check encodeParameters(types("string"), ["not the owner"]);
    test:assertEquals(decodeRevertReason("0x08c379a0" + encoded), "not the owner");
    test:assertEquals(decodeRevertReason({"data": "0x08c379a0" + encoded}), "not the owner");
    test:assertEquals(decodeRevertReason("0x4e487b71" + word("11")), "Panic(0x11)");
    test:assertEquals(decodeRevertReason("0x12345678"), ());
    test:assertEquals(decodeRevertReason(()), ());
}

@test:Config
function testRlp() {
    test:assertEquals(encodeRlpInt(0), "80");
    test:assertEquals(encodeRlpInt(15), "0f");
    test:assertEquals(encodeRlpInt(1024), "820400");
    test:assertEquals(encodeRlpList([]), "c0");
    test:assertEquals(encodeRlpString(repeat("ab", 56)), "b838" + repeat("ab", 56));
    test:assertEquals(encodeRlpString(repeat("ab", 1024)), "b90400" + repeat("ab", 1024));
}
