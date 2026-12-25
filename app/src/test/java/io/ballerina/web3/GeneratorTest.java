/*
 * Copyright (c) 2018, WSO2 Inc. (http://www.wso2.org) All Rights Reserved.
 *
 * WSO2 Inc. licenses this file to you under the Apache License,
 * Version 2.0 (the "License"); you may not use this file except
 * in compliance with the License.
 * You may obtain a copy of the License at
 *
 *    http://www.apache.org/licenses/LICENSE-2.0
 *
 * Unless required by applicable law or agreed to in writing,
 * software distributed under the License is distributed on an
 * "AS IS" BASIS, WITHOUT WARRANTIES OR CONDITIONS OF ANY
 * KIND, either express or implied. See the License for the
 * specific language governing permissions and limitations
 * under the License.
 */

package io.ballerina.web3;

import io.ballerina.web3.abi.AbiEntry;
import io.ballerina.web3.abi.AbiReader;
import io.ballerina.web3.generator.ClientGenerator;
import io.ballerina.web3.generator.utils.CodeGeneratorUtils;
import org.testng.Assert;
import org.testng.annotations.DataProvider;
import org.testng.annotations.Test;

import java.io.IOException;
import java.nio.file.Files;
import java.nio.file.Path;
import java.util.List;

/**
 * Tests the ABI reader and the generated client.
 */
public class GeneratorTest {

    private static final String KITCHEN = "app/src/test/abi/Kitchen.json";

    static List<AbiEntry> readAbi(String json) throws IOException {
        Path file = Files.createTempFile("abi", ".json");
        try {
            Files.writeString(file, json);
            return new AbiReader(file.toString()).read();
        } finally {
            Files.delete(file);
        }
    }

    private static String generate(String path, boolean wideIntegersAsString) throws Exception {
        return ClientGenerator.generate(new AbiReader(path).read(), wideIntegersAsString);
    }

    private static void assertContains(String source, String... parts) {
        for (String part : parts) {
            Assert.assertTrue(source.contains(part), "Missing: " + part + "\nin:\n" + source);
        }
    }

    @Test
    public void testFunctionSelector() throws IOException {
        AbiEntry transfer = readAbi("""
                [{"type": "function", "name": "transfer", "inputs": [{"type": "address"}, {"type": "uint256"}]}]
                """).get(0);
        Assert.assertEquals(transfer.getSignature(), "transfer(address,uint256)");
        Assert.assertEquals(CodeGeneratorUtils.generateFunctionSelector(transfer), "a9059cbb");
    }

    @Test
    public void testTupleSignature() throws IOException {
        AbiEntry add = new AbiReader(KITCHEN).read().stream().filter(e -> "add".equals(e.getName())).findFirst()
                .orElseThrow();
        Assert.assertEquals(add.getSignature(), "add((uint256,string,(bool,bytes32[]),int8))");
        // Calculated by the Solidity compiler
        Assert.assertEquals(CodeGeneratorUtils.generateFunctionSelector(add), "d9799499");
    }

    @Test
    public void testOldCompilerOutput() throws IOException {
        List<AbiEntry> entries = readAbi("""
                [{"type": "function", "name": "a", "constant": true, "payable": false},
                 {"type": "function", "name": "b", "constant": false, "payable": true}]
                """);
        Assert.assertTrue(entries.get(0).isReadOnly());
        Assert.assertFalse(entries.get(1).isReadOnly());
        Assert.assertTrue(entries.get(1).isPayable());
    }

    @DataProvider
    public Object[][] invalidAbis() {
        return new Object[][] {{"{}", "missing 'abi' field"}, {"[]", "Empty ABI"}, {"not json", "Invalid ABI JSON"}};
    }

    @Test(dataProvider = "invalidAbis")
    public void testInvalidAbi(String json, String message) {
        IOException e = Assert.expectThrows(IOException.class, () -> readAbi(json));
        Assert.assertTrue(e.getMessage().contains(message), e.getMessage());
    }

    @Test
    public void testToken() throws Exception {
        assertContains(generate("Token.json", false),
                "EVENT_TRANSFER = \"0xddf252ad1be2c89b69c2b068fc378daa952ba7f163c4a11628f55a4df523b3ef\"",
                "post balanceOf(string owner) returns decimal|error",
                "post safeTransferFrom(string 'from, string to, Integer tokenId, TransactionOptions options = {})",
                "post safeTransferFrom2(string 'from, string to, Integer tokenId, byte[] data, "
                        + "TransactionOptions options = {}) returns string|error",
                "post getListedNFTs() returns TokenInfo[]|error");
    }

    @Test
    public void testTypesAndNames() throws Exception {
        String source = generate(KITCHEN, false);
        assertContains(source,
                "public type Inner record {|\n    boolean ok;\n    byte[][] hashes;\n|};",
                "public type Item record {|\n    decimal id;\n    string name;\n    Inner inner;\n    int type_;\n|};",
                // Solidity and Ballerina write array dimensions in opposite orders.
                "post echoArrays(int[][2] a, string[] b, byte[2][] c, Integer[] d) returns "
                        + "record {|int[][2] value0; string[] value1; byte[2][] value2; decimal[] value3;|}|error",
                "record {|decimal value0; decimal b_; int 'from; decimal value3;|}|error",
                "post 'transaction() returns decimal|error",
                "post 'check(Integer x) returns error?",
                "post send(Integer options, TransactionOptions options2 = {})");
        assertContains(generate(KITCHEN, true), "post 'transaction() returns string|error", "    string id;");
    }

    @Test
    public void testStructsWithTheSameName() throws Exception {
        String abi = """
                [{"name": "f", "stateMutability": "view", "outputs": [], "inputs": [
                    {"name": "a", "type": "tuple", "internalType": "struct A.Data",
                     "components": [{"name": "x", "type": "bool"}]},
                    {"name": "b", "type": "tuple", "internalType": "struct B.Data",
                     "components": [{"name": "y", "type": "string"}]},
                    {"name": "c", "type": "tuple", "internalType": "struct A.Data",
                     "components": [{"name": "x", "type": "bool"}]},
                    {"name": "d", "type": "tuple", "internalType": "struct Signature",
                     "components": [{"name": "", "type": "bytes"}]}]}]
                """;
        assertContains(ClientGenerator.generate(readAbi(abi), false),
                "post f(Data a, Data2 b, Data c, Signature2 d) returns error?", "    byte[] value0;");
    }

    @Test
    public void testUnsupportedType() throws IOException {
        List<AbiEntry> entries = readAbi("[{\"name\": \"f\", \"inputs\": [{\"type\": \"function\"}]}]");
        Assert.expectThrows(IllegalArgumentException.class, () -> ClientGenerator.generate(entries, false));
    }
}
