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

import io.ballerina.compiler.syntax.tree.SyntaxInfo;

import java.util.Set;

/**
 * Converts Solidity names to Ballerina identifiers.
 */
public class BallerinaUtils {

    private BallerinaUtils() {
    }

    /**
     * Returns the name with the characters that Ballerina does not allow replaced, or the default for empty names.
     */
    public static String sanitizeName(String name, String defaultName) {
        if (name == null || name.isEmpty()) {
            return defaultName;
        }
        String sanitized = name.replaceAll("[^a-zA-Z0-9_]", "_");
        return Character.isDigit(sanitized.charAt(0)) ? "_" + sanitized : sanitized;
    }

    /**
     * Returns the name as it must be written in source code. Reserved words are quoted, for example {@code 'type}.
     */
    public static String toIdentifier(String name) {
        // A single underscore is not a valid identifier either.
        return SyntaxInfo.isKeyword(name) || name.equals("_") ? "'" + name : name;
    }

    /**
     * Returns the name, with a number at the end if it is already used, and marks it as used.
     */
    public static String makeUnique(String name, Set<String> usedNames) {
        String unique = name;
        for (int i = 2; !usedNames.add(unique); i++) {
            unique = name + i;
        }
        return unique;
    }
}
