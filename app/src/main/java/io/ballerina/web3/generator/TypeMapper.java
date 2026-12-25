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

import io.ballerina.web3.abi.AbiParameter;
import io.ballerina.web3.generator.utils.BallerinaUtils;

import java.util.ArrayList;
import java.util.HashSet;
import java.util.LinkedHashMap;
import java.util.List;
import java.util.Map;
import java.util.Set;
import java.util.regex.Matcher;
import java.util.regex.Pattern;

/**
 * Maps Solidity types to Ballerina types, and collects the record types that represent Solidity structs.
 */
class TypeMapper {

    private static final Pattern ARRAY_SIZE = Pattern.compile("\\[(\\d*)]");
    private static final Pattern INTEGER = Pattern.compile("(u?)int(\\d*)");
    private static final Pattern FIXED_BYTES = Pattern.compile("bytes([1-9]|[12]\\d|3[0-2])");

    // The names of the types in utils.bal and signer.bal
    private static final Set<String> RUNTIME_TYPES = Set.of("Integer", "AbiParameter", "TransactionOptions",
            "Signature", "Signer", "RpcErrorDetail", "RpcError", "LocalSigner", ClientGenerator.CLIENT_NAME);

    private final boolean wideIntegersAsString;
    private final Set<String> usedNames = new HashSet<>(RUNTIME_TYPES);
    // Maps the Solidity name and the fields of a struct to the name of its record type
    private final Map<String, String> recordNames = new LinkedHashMap<>();
    private final List<String> recordDefinitions = new ArrayList<>();

    TypeMapper(boolean wideIntegersAsString) {
        this.wideIntegersAsString = wideIntegersAsString;
    }

    List<String> getRecordDefinitions() {
        return recordDefinitions;
    }

    /**
     * Returns the type of a function parameter. Large integers accept more types here than they do elsewhere.
     */
    String toInputType(AbiParameter parameter) {
        return toBallerinaType(parameter, "Integer");
    }

    String toOutputType(AbiParameter parameter) {
        return toBallerinaType(parameter, wideIntegersAsString ? "string" : "decimal");
    }

    private String toBallerinaType(AbiParameter parameter, String wideIntegerType) {
        String type = parameter.getType();
        int bracket = type.indexOf('[');
        String baseType = bracket < 0 ? type : type.substring(0, bracket);

        // Solidity writes the outermost array last (uint8[2][] is a list of pairs) but Ballerina writes it first.
        StringBuilder dimensions = new StringBuilder();
        if (bracket >= 0) {
            Matcher matcher = ARRAY_SIZE.matcher(type.substring(bracket));
            while (matcher.find()) {
                dimensions.insert(0, matcher.group());
            }
        }

        if (baseType.equals("bytes") || FIXED_BYTES.matcher(baseType).matches()) {
            return "byte" + dimensions + "[]";
        }
        return toBallerinaBaseType(parameter, baseType, wideIntegerType) + dimensions;
    }

    private String toBallerinaBaseType(AbiParameter parameter, String baseType, String wideIntegerType) {
        switch (baseType) {
            case "bool":
                return "boolean";
            case "address":
            case "string":
                return "string";
            case "tuple":
                return toRecordType(parameter);
            default:
                Matcher integer = INTEGER.matcher(baseType);
                if (!integer.matches()) {
                    throw new IllegalArgumentException("unsupported Solidity type: " + parameter.getType());
                }
                int bits = integer.group(2).isEmpty() ? 256 : Integer.parseInt(integer.group(2));
                boolean unsigned = !integer.group(1).isEmpty();
                return bits < 64 || (bits == 64 && !unsigned) ? "int" : wideIntegerType;
        }
    }

    private String toRecordType(AbiParameter parameter) {
        List<AbiParameter> components = parameter.getComponents();
        List<String> fieldNames = toFieldNames(components, "value");
        StringBuilder docs = new StringBuilder();
        StringBuilder fields = new StringBuilder();
        for (int i = 0; i < components.size(); i++) {
            String identifier = BallerinaUtils.toIdentifier(fieldNames.get(i));
            docs.append("# + %s - Solidity type: %s%n".formatted(identifier, components.get(i).getCanonicalType()));
            fields.append("    %s %s;%n".formatted(toOutputType(components.get(i)), identifier));
        }

        String solidityName = getStructName(parameter);
        return recordNames.computeIfAbsent(solidityName + "\n" + fields, key -> {
            String name = BallerinaUtils.makeUnique(solidityName, usedNames);
            recordDefinitions.add("# Represents the Solidity struct %s.%n#%n%spublic type %s record {|%n%s|};%n"
                    .formatted(solidityName, docs, name, fields));
            return name;
        });
    }

    // The internal type looks like "struct Marketplace.Listing[]". Older compilers do not provide it.
    private static String getStructName(AbiParameter parameter) {
        String internalType = parameter.getInternalType();
        String name;
        if (internalType != null && internalType.startsWith("struct ")) {
            name = internalType.replaceFirst("\\[.*", "");
            name = name.substring(Math.max(name.lastIndexOf('.'), name.lastIndexOf(' ')) + 1);
        } else {
            name = parameter.getName().replaceFirst("^_+", "") + "Tuple";
        }
        name = BallerinaUtils.sanitizeName(name, "Tuple");
        return Character.toUpperCase(name.charAt(0)) + name.substring(1);
    }

    /**
     * Returns a unique name for each parameter. Those without a name are numbered.
     */
    static List<String> toFieldNames(List<? extends AbiParameter> parameters, String prefix) {
        Set<String> used = new HashSet<>();
        List<String> names = new ArrayList<>();
        for (int i = 0; i < parameters.size(); i++) {
            String name = BallerinaUtils.sanitizeName(parameters.get(i).getName(), prefix + i);
            names.add(BallerinaUtils.makeUnique(name, used));
        }
        return names;
    }

    /**
     * Returns the Ballerina expression that describes the types to the encoder and the decoder.
     */
    static String toDescriptors(List<? extends AbiParameter> parameters, String prefix) {
        List<String> names = toFieldNames(parameters, prefix);
        List<String> descriptors = new ArrayList<>();
        for (int i = 0; i < parameters.size(); i++) {
            AbiParameter parameter = parameters.get(i);
            String components = parameter.getComponents().isEmpty() ? ""
                    : ", components: " + toDescriptors(parameter.getComponents(), "value");
            descriptors.add("{name: \"%s\", 'type: \"%s\"%s}".formatted(names.get(i), parameter.getType(),
                    components));
        }
        return "[" + String.join(", ", descriptors) + "]";
    }
}
