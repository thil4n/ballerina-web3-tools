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

import io.ballerina.cli.launcher.BLauncherException;
import io.ballerina.web3.cli.Cli;
import picocli.CommandLine;

/**
 * Runs the tool without the Ballerina CLI, which is useful during development.
 */
public class Main {

    private Main() {
    }

    public static void main(String[] args) {
        Cli cli = new Cli();
        try {
            new CommandLine(cli).parseArgs(args);
            cli.execute();
        } catch (CommandLine.ParameterException e) {
            System.err.println("error: " + e.getMessage());
            System.exit(2);
        } catch (BLauncherException e) {
            e.getDetailedMessages().forEach(System.err::println);
            System.exit(1);
        }
    }
}
