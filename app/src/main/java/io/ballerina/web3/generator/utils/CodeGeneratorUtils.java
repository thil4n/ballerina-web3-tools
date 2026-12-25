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

package io.ballerina.web3.generator.utils;

import io.ballerina.web3.abi.AbiEntry;
import org.bouncycastle.jcajce.provider.digest.Keccak;

import java.nio.charset.StandardCharsets;
import java.util.HexFormat;

/**
 * Calculates the hashes that identify functions and events.
 */
public class CodeGeneratorUtils {

    private CodeGeneratorUtils() {
    }

    public static String hashKeccak256(String str) {
        return HexFormat.of().formatHex(new Keccak.Digest256().digest(str.getBytes(StandardCharsets.UTF_8)));
    }

    public static String generateFunctionSelector(AbiEntry function) {
        return hashKeccak256(function.getSignature()).substring(0, 8);
    }
}
