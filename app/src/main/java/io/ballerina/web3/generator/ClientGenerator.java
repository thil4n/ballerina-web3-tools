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

import io.ballerina.compiler.syntax.tree.SyntaxTree;
import io.ballerina.tools.diagnostics.Diagnostic;
import io.ballerina.tools.diagnostics.DiagnosticSeverity;
import io.ballerina.tools.text.TextDocuments;
import io.ballerina.web3.abi.AbiEntry;
import io.ballerina.web3.generator.utils.BallerinaUtils;
import io.ballerina.web3.generator.utils.CodeGeneratorUtils;
import org.ballerinalang.formatter.core.Formatter;
import org.ballerinalang.formatter.core.FormatterException;

import java.util.HashSet;
import java.util.List;
import java.util.Locale;
import java.util.Set;

/**
 * Generates the source code of the client.
 */
public class ClientGenerator {

    static final String CLIENT_NAME = "Web3";

    private ClientGenerator() {
    }

    public static String generate(List<AbiEntry> abiEntries, boolean wideIntegersAsString) throws FormatterException {
        List<AbiEntry> functions = abiEntries.stream().filter(entry -> "function".equals(entry.getType())).toList();
        List<AbiEntry> events = abiEntries.stream()
                .filter(entry -> "event".equals(entry.getType()) && !entry.isAnonymous()).toList();

        TypeMapper typeMapper = new TypeMapper(wideIntegersAsString);
        String functionSource = new DynamicFunctionGenerator(typeMapper).generate(functions);

        StringBuilder source = new StringBuilder("import ballerina/http;\n\n");
        source.append(generateEventTopics(events));
        typeMapper.getRecordDefinitions().forEach(definition -> source.append(definition).append("\n"));
        source.append("# Client for the contract, with helpers for the Ethereum JSON-RPC API.\n")
                .append("public isolated client class ").append(CLIENT_NAME).append(" {\n")
                .append(StaticFunctionGenerator.generate(wideIntegersAsString))
                .append(functionSource)
                .append("}\n");

        SyntaxTree syntaxTree = SyntaxTree.from(TextDocuments.from(source.toString()));
        for (Diagnostic diagnostic : syntaxTree.diagnostics()) {
            if (diagnostic.diagnosticInfo().severity() == DiagnosticSeverity.ERROR) {
                throw new IllegalStateException("the generated code is invalid: " + diagnostic);
            }
        }
        return Formatter.format(syntaxTree).toSourceCode();
    }

    private static String generateEventTopics(List<AbiEntry> events) {
        Set<String> usedNames = new HashSet<>();
        StringBuilder source = new StringBuilder();
        for (AbiEntry event : events) {
            String name = BallerinaUtils.sanitizeName(event.getName(), "_").replaceAll("([a-z])([A-Z])", "$1_$2")
                    .toUpperCase(Locale.ROOT);
            source.append("# Topic hash of the event %s.%npublic const string %s = \"0x%s\";%n%n".formatted(
                    event.getSignature(), BallerinaUtils.makeUnique("EVENT_" + name, usedNames),
                    CodeGeneratorUtils.hashKeccak256(event.getSignature())));
        }
        return source.toString();
    }
}
