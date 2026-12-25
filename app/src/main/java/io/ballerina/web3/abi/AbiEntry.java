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

import com.fasterxml.jackson.annotation.JsonIgnoreProperties;
import com.fasterxml.jackson.annotation.JsonProperty;

import java.util.List;
import java.util.stream.Collectors;

/**
 * An entry in the ABI, such as a function or an event.
 */
@JsonIgnoreProperties(ignoreUnknown = true)
public class AbiEntry {
    @JsonProperty("name")
    private String name;

    // The ABI specification lets functions leave out the type.
    @JsonProperty("type")
    private String type = "function";

    @JsonProperty("stateMutability")
    private String stateMutability;

    @JsonProperty("inputs")
    private List<AbiInput> inputs;

    @JsonProperty("outputs")
    private List<AbiOutput> outputs;

    // Compilers older than Solidity 0.5 use these two instead of stateMutability.
    @JsonProperty("constant")
    private boolean constant;

    @JsonProperty("payable")
    private boolean payable;

    @JsonProperty("anonymous")
    private boolean anonymous;

    public String getName() {
        return name;
    }

    public List<AbiInput> getInputs() {
        return inputs == null ? List.of() : inputs;
    }

    public List<AbiOutput> getOutputs() {
        return outputs == null ? List.of() : outputs;
    }

    public String getType() {
        return type;
    }

    public boolean isAnonymous() {
        return anonymous;
    }

    /**
     * Returns whether the function can be called without sending a transaction.
     */
    public boolean isReadOnly() {
        return stateMutability == null ? constant : stateMutability.equals("view") || stateMutability.equals("pure");
    }

    public boolean isPayable() {
        return stateMutability == null ? payable : stateMutability.equals("payable");
    }

    /**
     * Returns the canonical signature, for example {@code transfer(address,uint256)}.
     */
    public String getSignature() {
        return getInputs().stream().map(AbiParameter::getCanonicalType)
                .collect(Collectors.joining(",", name + "(", ")"));
    }
}
