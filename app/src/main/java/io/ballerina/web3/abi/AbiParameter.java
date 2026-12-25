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
 * A value in the ABI: a function input or output, an event input, or a member of a tuple.
 */
@JsonIgnoreProperties(ignoreUnknown = true)
public class AbiParameter {
    @JsonProperty("name")
    private String name;

    @JsonProperty("type")
    private String type;

    @JsonProperty("internalType")
    private String internalType;

    @JsonProperty("components")
    private List<AbiParameter> components;

    public String getName() {
        return name == null ? "" : name;
    }

    public String getType() {
        return type;
    }

    public String getInternalType() {
        return internalType;
    }

    public List<AbiParameter> getComponents() {
        return components == null ? List.of() : components;
    }

    /**
     * Returns the type as it appears in function and event signatures. Tuples are written as a list of their members.
     */
    public String getCanonicalType() {
        if (!type.startsWith("tuple")) {
            return type;
        }
        return getComponents().stream().map(AbiParameter::getCanonicalType).collect(Collectors.joining(",", "(", ")"))
                + type.substring("tuple".length());
    }
}
