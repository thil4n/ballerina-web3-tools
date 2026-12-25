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

package io.ballerina.web3.generator;

import io.ballerina.web3.abi.AbiEntry;
import io.ballerina.web3.generator.utils.FileUtils;
import org.ballerinalang.formatter.core.FormatterException;

import java.io.IOException;
import java.nio.file.Path;
import java.util.LinkedHashMap;
import java.util.List;
import java.util.Map;

/**
 * Generates the client and the files it depends on.
 */
public class Generator {

    private Generator() {
    }

    /**
     * Generates the files.
     *
     * @param abiEntries           the ABI of the contract
     * @param outputDir            directory to write the files to
     * @param withSigner           whether to include a signer that uses a private key
     * @param wideIntegersAsString whether to return integers that do not fit in an int as strings instead of decimals
     */
    public static void generate(List<AbiEntry> abiEntries, Path outputDir, boolean withSigner,
            boolean wideIntegersAsString) throws IOException, FormatterException {
        Map<String, String> files = new LinkedHashMap<>();
        files.put("client.bal", ClientGenerator.generate(abiEntries, wideIntegersAsString));
        files.put("utils.bal", FileUtils.readResource("utils.bal"));
        if (withSigner) {
            files.put("signer.bal", FileUtils.readResource("signer.bal"));
        }
        FileUtils.writeGeneratedFiles(outputDir, files);
    }
}
