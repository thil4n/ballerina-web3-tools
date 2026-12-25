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

/**
 * Generates the members of the client that do not depend on the contract.
 */
class StaticFunctionGenerator {

    private StaticFunctionGenerator() {
    }

    static String generate(boolean wideIntegersAsString) {
        return """
                private final http:Client rpcClient;
                private string address;
                private string sender = "";
                private Signer? signer = ();

                # Initializes the client.
                #
                # + api - URL of the Ethereum JSON-RPC API
                # + address - Address of the contract
                # + clientConfig - Configuration of the HTTP client
                # + return - An error if the initialization fails
                public isolated function init(string api, string address,
                        http:ClientConfiguration clientConfig = {httpVersion: http:HTTP_1_1}) returns error? {
                    self.address = check normalizeAddress(address);
                    self.rpcClient = check new (api, clientConfig);
                }

                # Changes the address of the contract.
                #
                # + address - Address of the contract
                # + return - An error if the address is invalid
                public isolated function setContractAddress(string address) returns error? {
                    string normalized = check normalizeAddress(address);
                    lock {
                        self.address = normalized;
                    }
                }

                # Sets the account that sends transactions. The Ethereum node must manage the keys of this account.
                # Use `setSigner` for other accounts.
                #
                # + sender - Address of the account
                # + return - An error if the address is invalid
                public isolated function setSender(string sender) returns error? {
                    string normalized = check normalizeAddress(sender);
                    lock {
                        self.sender = normalized;
                    }
                }

                # Sets the signer that signs transactions before they are sent to the Ethereum node.
                #
                # + signer - The signer
                public isolated function setSigner(Signer signer) {
                    lock {
                        self.signer = signer;
                    }
                }

                # Returns the accounts that the Ethereum node manages.
                #
                # + return - Addresses of the accounts or an error
                public isolated function getAccounts() returns string[]|error {
                    json accounts = check callRpc(self.rpcClient, "eth_accounts");
                    return accounts.cloneWithType();
                }

                # Returns the balance of an account.
                #
                # + address - Address of the account
                # + return - Balance in Wei or an error
                public isolated function getBalance(string address) returns decimal|error {
                    return hexToDecimal(check callRpcForString(self.rpcClient, "eth_getBalance",
                            [check normalizeAddress(address), "latest"]));
                }

                # Returns the number of the latest block.
                #
                # + return - Block number or an error
                public isolated function getBlockNumber() returns int|error {
                    return callRpcForInt(self.rpcClient, "eth_blockNumber");
                }

                # Returns the number of transactions sent from an account.
                #
                # + address - Address of the account
                # + return - Number of transactions or an error
                public isolated function getTransactionCount(string address) returns int|error {
                    return callRpcForInt(self.rpcClient, "eth_getTransactionCount",
                            [check normalizeAddress(address), "latest"]);
                }

                # Returns the receipt of a transaction.
                #
                # + transactionHash - Hash of the transaction
                # + return - The receipt, `()` if the transaction is not in a block yet, or an error
                public isolated function getTransactionReceipt(string transactionHash) returns map<json>?|error {
                    json receipt = check callRpc(self.rpcClient, "eth_getTransactionReceipt", [transactionHash]);
                    return receipt.cloneWithType();
                }

                # Returns the current gas price.
                #
                # + return - Gas price in Wei or an error
                public isolated function getGasPrice() returns decimal|error {
                    return hexToDecimal(check callRpcForString(self.rpcClient, "eth_gasPrice"));
                }

                # Returns the chain ID of the network.
                #
                # + return - Chain ID or an error
                public isolated function getChainId() returns int|error {
                    return callRpcForInt(self.rpcClient, "eth_chainId");
                }

                # Converts Wei to Ether.
                #
                # + weiAmount - Amount in Wei
                # + return - Amount in Ether
                public isolated function weiToEther(decimal weiAmount) returns decimal {
                    return weiAmount / 1000000000000000000d;
                }

                # Converts Ether to Wei.
                #
                # + etherValue - Amount in Ether
                # + return - Amount in Wei
                public isolated function ethToWei(decimal etherValue) returns decimal {
                    return etherValue * 1000000000000000000d;
                }

                private isolated function getAddress() returns string {
                    lock {
                        return self.address;
                    }
                }

                private isolated function getSender() returns string {
                    lock {
                        return self.sender;
                    }
                }

                private isolated function getSigner() returns Signer? {
                    lock {
                        return self.signer;
                    }
                }

                private isolated function read(string selector, AbiParameter[] inputs, anydata[] values,
                        AbiParameter[] outputs) returns map<anydata>|error {
                    string data = selector + check encodeParameters(inputs, values);
                    Signer? signer = self.getSigner();
                    string caller = signer is () ? self.getSender() : signer.getAddress();
                    string response = check callContract(self.rpcClient, caller, self.getAddress(), data);
                    anydata[] results = check decodeParameters(outputs, response, %s);
                    return map from int i in 0 ..< outputs.length()
                        select [outputs[i].name, results[i]];
                }

                private isolated function send(string selector, AbiParameter[] inputs, anydata[] values,
                        TransactionOptions options) returns string|error {
                    string data = selector + check encodeParameters(inputs, values);
                    return sendTransaction(self.rpcClient, self.getSigner(), self.getSender(), self.getAddress(), data,
                            options);
                }

                """.formatted(wideIntegersAsString);
    }
}
