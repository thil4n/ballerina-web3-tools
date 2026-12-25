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
import io.ballerina.web3.abi.AbiInput;
import io.ballerina.web3.abi.AbiOutput;
import io.ballerina.web3.generator.utils.BallerinaUtils;
import io.ballerina.web3.generator.utils.CodeGeneratorUtils;

import java.util.ArrayList;
import java.util.HashSet;
import java.util.List;
import java.util.Set;

/**
 * Generates a resource method for each function of the contract.
 */
class DynamicFunctionGenerator {

    private final TypeMapper typeMapper;

    DynamicFunctionGenerator(TypeMapper typeMapper) {
        this.typeMapper = typeMapper;
    }

    String generate(List<AbiEntry> functions) {
        // Ballerina has no overloading. The first overload keeps the name and the others get a number.
        Set<String> usedNames = new HashSet<>();
        functions.forEach(function -> usedNames.add(BallerinaUtils.sanitizeName(function.getName(), "_")));
        Set<String> firstOverloads = new HashSet<>();

        StringBuilder source = new StringBuilder();
        for (AbiEntry function : functions) {
            String name = BallerinaUtils.sanitizeName(function.getName(), "_");
            if (!firstOverloads.add(name)) {
                name = BallerinaUtils.makeUnique(name, usedNames);
            }
            source.append(generateFunction(function, name)).append("\n");
        }
        return source.toString();
    }

    private String generateFunction(AbiEntry function, String name) {
        List<AbiInput> inputs = function.getInputs();
        List<String> names = TypeMapper.toFieldNames(inputs, "param");
        List<String> parameters = new ArrayList<>();
        List<String> arguments = new ArrayList<>();
        StringBuilder docs = new StringBuilder("# %s %s.%n#%n"
                .formatted(function.isReadOnly() ? "Calls" : "Sends a transaction to", function.getSignature()));

        for (int i = 0; i < inputs.size(); i++) {
            String identifier = BallerinaUtils.toIdentifier(names.get(i));
            parameters.add(typeMapper.toInputType(inputs.get(i)) + " " + identifier);
            arguments.add(identifier);
            docs.append("# + %s - Solidity type: %s%n".formatted(identifier, inputs.get(i).getCanonicalType()));
        }

        String call = "\"0x%s\", %s, [%s]".formatted(CodeGeneratorUtils.generateFunctionSelector(function),
                TypeMapper.toDescriptors(inputs, "param"), String.join(", ", arguments));
        String returnType;
        String body;
        if (function.isReadOnly()) {
            returnType = toReturnType(function.getOutputs());
            body = generateReadBody(function.getOutputs(), call);
            docs.append("# + return - %s%n".formatted(function.getOutputs().isEmpty() ? "An error if the call fails"
                    : "The result or an error"));
        } else {
            String options = BallerinaUtils.makeUnique("options", new HashSet<>(names));
            parameters.add("TransactionOptions " + options + " = {}");
            returnType = "string|error";
            body = "return self.send(%s, %s);".formatted(call, options);
            docs.append("# + %s - Transaction settings%s%n".formatted(options,
                    function.isPayable() ? ", including the amount of Wei to send" : ""));
            docs.append("# + return - The transaction hash or an error%n".formatted());
        }

        return "%sisolated resource function post %s(%s) returns %s {%n%s%n}%n".formatted(docs,
                BallerinaUtils.toIdentifier(name), String.join(", ", parameters), returnType, body);
    }

    private String toReturnType(List<AbiOutput> outputs) {
        if (outputs.isEmpty()) {
            return "error?";
        }
        if (outputs.size() == 1) {
            return typeMapper.toOutputType(outputs.get(0)) + "|error";
        }
        List<String> names = TypeMapper.toFieldNames(outputs, "value");
        StringBuilder recordType = new StringBuilder("record {|");
        for (int i = 0; i < outputs.size(); i++) {
            recordType.append(typeMapper.toOutputType(outputs.get(i))).append(" ")
                    .append(BallerinaUtils.toIdentifier(names.get(i))).append("; ");
        }
        return recordType.append("|}|error").toString();
    }

    private String generateReadBody(List<AbiOutput> outputs, String call) {
        String arguments = call + ", " + TypeMapper.toDescriptors(outputs, "value");
        return switch (outputs.size()) {
            case 0 -> "_ = check self.read(%s);".formatted(arguments);
            case 1 -> "return (check self.read(%s)).get(\"%s\").cloneWithType();".formatted(arguments,
                    TypeMapper.toFieldNames(outputs, "value").get(0));
            default -> "return (check self.read(%s)).cloneWithType();".formatted(arguments);
        };
    }
}
