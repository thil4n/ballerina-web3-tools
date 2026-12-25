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

import io.ballerina.cli.BLauncherCmd;
import io.ballerina.cli.launcher.BLauncherException;
import io.ballerina.web3.cli.Cli;
import org.testng.Assert;
import org.testng.annotations.AfterMethod;
import org.testng.annotations.BeforeMethod;
import org.testng.annotations.Test;
import picocli.CommandLine;

import java.io.IOException;
import java.nio.file.Files;
import java.nio.file.Path;
import java.util.Comparator;
import java.util.List;
import java.util.ServiceLoader;
import java.util.stream.Stream;

/**
 * Tests the command.
 */
public class CliTest {

    private Path outputDir;

    @BeforeMethod
    public void createOutputDir() throws IOException {
        outputDir = Files.createTempDirectory("web3");
    }

    @AfterMethod
    public void deleteOutputDir() throws IOException {
        try (Stream<Path> paths = Files.walk(outputDir)) {
            for (Path path : paths.sorted(Comparator.reverseOrder()).toList()) {
                Files.delete(path);
            }
        }
    }

    private static void execute(String... args) {
        Cli cli = new Cli();
        new CommandLine(cli).parseArgs(args);
        cli.execute();
    }

    private List<String> listFiles() throws IOException {
        try (Stream<Path> paths = Files.list(outputDir)) {
            return paths.map(path -> path.getFileName().toString()).sorted().toList();
        }
    }

    @Test
    public void testBallerinaFindsTheCommand() {
        Assert.assertTrue(ServiceLoader.load(BLauncherCmd.class).stream().anyMatch(p -> p.type() == Cli.class));
    }

    @Test
    public void testGenerateTwice() throws IOException {
        execute("-a", "SimpleStorage.json", "-o", outputDir.toString());
        Assert.assertEquals(listFiles(), List.of("client.bal", "utils.bal"));
        execute("-a", "Token.json", "-o", outputDir.toString(), "--with-signer");
        Assert.assertEquals(listFiles(), List.of("client.bal", "signer.bal", "utils.bal"));
        Assert.assertTrue(Files.readString(outputDir.resolve("client.bal")).contains("safeTransferFrom"));
    }

    @Test
    public void testExistingFilesAreKept() throws IOException {
        Path userFile = outputDir.resolve("utils.bal");
        Files.writeString(userFile, "// my code");
        BLauncherException e = Assert.expectThrows(BLauncherException.class,
                () -> execute("-a", "SimpleStorage.json", "-o", outputDir.toString()));
        Assert.assertTrue(e.getMessages().get(0).contains("utils.bal"), e.getMessages().toString());
        Assert.assertEquals(Files.readString(userFile), "// my code");
        Assert.assertEquals(listFiles(), List.of("utils.bal"));
    }

    @Test
    public void testMissingAbi() {
        Assert.expectThrows(BLauncherException.class, () -> execute("-o", outputDir.toString()));
        Assert.expectThrows(BLauncherException.class, () -> execute("-a", "missing.json"));
    }
}
