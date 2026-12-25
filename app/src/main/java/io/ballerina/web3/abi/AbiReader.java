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

package io.ballerina.web3.abi;

import com.fasterxml.jackson.core.JsonProcessingException;
import com.fasterxml.jackson.databind.JsonNode;
import com.fasterxml.jackson.databind.ObjectMapper;

import java.io.File;
import java.io.IOException;
import java.util.List;

/**
 * Reads the ABI of a contract. Both a plain ABI array (solc) and a build artifact with an {@code abi} field (Truffle,
 * Hardhat and Foundry) are supported.
 */
public class AbiReader {

    private final String abiPath;

    public AbiReader(String abiPath) {
        this.abiPath = abiPath;
    }

    public List<AbiEntry> read() throws IOException {
        File file = new File(abiPath);
        if (!file.isFile()) {
            throw new IOException("ABI file not found: " + abiPath);
        }

        ObjectMapper objectMapper = new ObjectMapper();
        AbiEntry[] abiEntries;
        try {
            JsonNode root = objectMapper.readTree(file);
            abiEntries = root.isArray() ? objectMapper.treeToValue(root, AbiEntry[].class)
                    : objectMapper.treeToValue(root, ContractJson.class).getAbi();
        } catch (JsonProcessingException e) {
            throw new IOException("Invalid ABI JSON in " + abiPath + ": " + e.getOriginalMessage(), e);
        }

        if (abiEntries == null) {
            throw new IOException("Invalid ABI JSON: missing 'abi' field in " + abiPath);
        }
        if (abiEntries.length == 0) {
            throw new IOException("Empty ABI in: " + abiPath);
        }
        return List.of(abiEntries);
    }
}
