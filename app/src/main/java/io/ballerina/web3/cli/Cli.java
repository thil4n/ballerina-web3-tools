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

package io.ballerina.web3.cli;

import io.ballerina.cli.BLauncherCmd;
import io.ballerina.cli.launcher.LauncherUtils;
import io.ballerina.web3.abi.AbiReader;
import io.ballerina.web3.generator.Generator;
import org.ballerinalang.formatter.core.FormatterException;
import picocli.CommandLine;
import picocli.CommandLine.Command;
import picocli.CommandLine.Option;

import java.io.IOException;
import java.nio.file.Path;

/**
 * The {@code bal web3} command.
 */
@Command(name = "web3", description = "Generates a Ballerina client from the ABI of an Ethereum smart contract.")
public class Cli implements BLauncherCmd {

    private static final String CMD_NAME = "web3";

    // Keep the version the same as bouncyCastleVersion in gradle.properties.
    private static final String SIGNER_INSTRUCTIONS = """

            LocalSigner needs Bouncy Castle. Add this to the Ballerina.toml of your package:

            [[platform.java21.dependency]]
            groupId = "org.bouncycastle"
            artifactId = "bcprov-jdk18on"
            version = "1.85"
            """;

    /**
     * The Ballerina type of the integers that do not fit in an int.
     */
    enum WideIntegerType { decimal, string }

    @Option(names = { "-a", "--abi" }, description = "Path to the ABI JSON file")
    private String abiPath;

    @Option(names = { "-o", "--output" }, description = "Output directory")
    private Path outputDir = Path.of("generated");

    @Option(names = { "--with-signer" }, description = "Generate a signer that uses a private key")
    private boolean withSigner;

    @Option(names = { "--wide-integers" }, description = "Type of the integers that do not fit in an int")
    private WideIntegerType wideIntegers = WideIntegerType.decimal;

    @Option(names = { "-h", "--help" }, usageHelp = true, description = "Display help information")
    private boolean helpFlag;

    @Override
    public void execute() {
        if (helpFlag) {
            StringBuilder help = new StringBuilder();
            printLongDesc(help);
            System.out.println(help);
            return;
        }
        if (abiPath == null || abiPath.isBlank()) {
            throw LauncherUtils.createUsageExceptionWithHelp("the ABI file is required: use -a <abi-file>");
        }

        try {
            Generator.generate(new AbiReader(abiPath).read(), outputDir, withSigner,
                    wideIntegers == WideIntegerType.string);
        } catch (IOException | FormatterException | IllegalArgumentException | IllegalStateException e) {
            throw LauncherUtils.createLauncherException("failed to generate the client: " + e.getMessage());
        }
        System.out.println("The client was generated in " + outputDir);
        if (withSigner) {
            System.out.print(SIGNER_INSTRUCTIONS);
        }
    }

    @Override
    public String getName() {
        return CMD_NAME;
    }

    @Override
    public void printLongDesc(StringBuilder out) {
        out.append("""
                Generates a Ballerina client from the ABI of an Ethereum smart contract.

                Usage:
                  """);
        printUsage(out);
        out.append("""

                Options:
                  -a, --abi <file>                    ABI JSON file, or a build artifact with an 'abi' field
                  -o, --output <directory>            Output directory (default: generated)
                      --with-signer                   Generate LocalSigner, which signs with a private key
                      --wide-integers <type>          Type of the integers that do not fit in an int:
                                                      decimal (default) or string
                  -h, --help                          Display this help
                """);
    }

    @Override
    public void printUsage(StringBuilder out) {
        out.append("bal web3 -a <abi-file> [-o <directory>] [--with-signer] [--wide-integers decimal|string]\n");
    }

    @Override
    public void setParentCmdParser(CommandLine parentCmdParser) {
        // The parent parser is not needed.
    }
}
