# Ballerina Web3 Tool

[![Build](https://github.com/thil4n/ballerina-web3-tools/actions/workflows/build-timestamped-master.yml/badge.svg)](https://github.com/thil4n/ballerina-web3-tools/actions/workflows/build-timestamped-master.yml)
[![GitHub Last Commit](https://img.shields.io/github/last-commit/thil4n/ballerina-web3-tools.svg)](https://github.com/thil4n/ballerina-web3-tools/commits/main)

The Ballerina Web3 Tool generates a type-safe [Ballerina](https://ballerina.io/) client from the ABI (Application Binary Interface) of an Ethereum smart contract. Every function of the contract becomes a method of the client, so you do not have to encode calls or decode results yourself.

- **All Solidity types**: integers up to 256 bits, strings, bytes, arrays, structs, and nested combinations of them.
- **Transactions**: signed by the node, by a private key, or by your own signer, such as a KMS.
- **Useful errors**: the revert reason of the contract is part of the error.
- **Ethereum helpers**: balances, receipts, gas prices, and conversions between Wei and Ether.

## Installation

The tool is not on Ballerina Central yet. Build it and install it from the local repository. You need [Ballerina](https://ballerina.io/downloads/) 2201.12.0 or later and [OpenJDK 21](https://adoptium.net/).

```bash
./gradlew build
cd tool-web3
bal pack
bal push --repository=local
bal tool pull web3:0.1.0 --repository=local
```

## Quick start

Run this in a Ballerina package:

```bash
bal web3 -a SimpleStorage.json
```

It writes `client.bal` and `utils.bal` to the `generated` directory. Ballerina includes that directory in the package, so you can use the client right away:

```ballerina
import ballerina/io;

public function main() returns error? {
    Web3 web3 = check new ("http://localhost:8545", "0x5FbDB2315678afecb367f032d93F642f64180aa3");

    // Send a transaction from an account that the node manages.
    check web3.setSender("0xf39Fd6e51aad88F6F4ce6aB8827279cffFb92266");
    string transactionHash = check web3->/store.post(42);
    io:println("Transaction: ", transactionHash);

    // Read from the contract.
    decimal value = check web3->/retrieve.post();
    io:println("Stored value: ", value);

    decimal balance = check web3.getBalance("0xf39Fd6e51aad88F6F4ce6aB8827279cffFb92266");
    io:println("Balance in Ether: ", web3.weiToEther(balance));
}
```

A transaction is only complete when it is in a block. `getTransactionReceipt` returns `()` until then, and the `status` field of the receipt shows whether the transaction succeeded.

## Options

| Option | Description |
|--------|-------------|
| `-a`, `--abi` | ABI JSON file, or a Truffle, Hardhat or Foundry build artifact. Required |
| `-o`, `--output` | Output directory. The default is `generated` |
| `--with-signer` | Also generate `LocalSigner`, which signs with a private key |
| `--wide-integers` | Type of the integers that do not fit in an `int`: `decimal` (default) or `string` |
| `-h`, `--help` | Display the help |

Running the tool again replaces the files it generated. It never replaces other files.

To use more than one contract in a package, generate each client in its own module, for example `bal web3 -a Token.json -o modules/token`.

## Sending transactions

Functions that change the state of the contract return the transaction hash. Their last parameter is optional and holds the transaction settings:

```ballerina
string hash = check web3->/buyNFT.post(1, {value: web3.ethToWei(0.5), gasLimit: 200000});
```

There are three ways to sign:

- **The node signs.** Call `setSender` with an account that the node manages. This is common for development nodes such as Hardhat and Anvil.
- **A private key signs.** Generate the client with `--with-signer`, and add Bouncy Castle to `Ballerina.toml`:

  ```toml
  [[platform.java21.dependency]]
  groupId = "org.bouncycastle"
  artifactId = "bcprov-jdk18on"
  version = "1.85"
  ```

  ```ballerina
  configurable string privateKey = ?;

  web3.setSigner(check new LocalSigner(privateKey));
  ```

  Keep the key in a secret store or in a `Config.toml` that is not committed.
- **Something else signs.** Implement the `Signer` type from `utils.bal` to use a KMS, an HSM or a wallet service, and pass it to `setSigner`.

With a signer, the client gets the nonce from the node, estimates the gas and the fees, and sends the signed transaction. It uses EIP-1559 transactions where the network supports them, and legacy transactions elsewhere. If you send several transactions at the same time from one account, set the `nonce` yourself.

## Types

| Solidity | Ballerina |
|----------|-----------|
| `uint8` to `uint56`, `int8` to `int64`, enums | `int` |
| Larger integers, such as `uint256` | `decimal`, or `string` with `--wide-integers string` |
| `bool` | `boolean` |
| `address`, `string` | `string` |
| `bytes`, `bytes1` to `bytes32` | `byte[]` |
| `T[]`, `T[n]` | `T[]`, `T[n]` |
| Structs | A record type with the name of the struct |
| Multiple return values | A record. Values without a name are called `value0`, `value1` and so on |

A `decimal` holds 34 significant digits, but a `uint256` can have 78. That is enough for token amounts, but not for values such as hashes or the maximum `uint256`. The client returns an error for these instead of rounding them. Use `--wide-integers string` for contracts that return them. As parameters, large integers can be an `int`, a `decimal` or a `string`, for example `"0xff"`.

Ballerina has no function overloading. The first overload keeps its name and the others get a number, such as `safeTransferFrom2`. The documentation of each method shows its Solidity signature. Names that are reserved words in Ballerina are quoted, such as `'from`.

## Client methods

| Method | Description |
|--------|-------------|
| `init(string api, string address, http:ClientConfiguration clientConfig)` | Create a client. The configuration is optional |
| `setContractAddress(string address)` | Change the contract address |
| `setSender(string sender)` | Set the account when the node signs |
| `setSigner(Signer signer)` | Set the signer |
| `getAccounts()` | Accounts that the node manages |
| `getBalance(string address)` | Balance in Wei |
| `getBlockNumber()` | Number of the latest block |
| `getTransactionCount(string address)` | Number of transactions sent from the account |
| `getTransactionReceipt(string transactionHash)` | Receipt of a transaction |
| `getGasPrice()` | Gas price in Wei |
| `getChainId()` | Chain ID |
| `weiToEther(decimal weiAmount)`, `ethToWei(decimal etherValue)` | Convert between Wei and Ether |

`client.bal` also has a constant with the topic hash of each event, such as `EVENT_TRANSFER`.

## Limitations

- Contracts cannot be deployed with the client.
- Events are not decoded. Only their topic hashes are generated.
- Custom Solidity errors are not decoded. Their encoded data is in the detail of the `RpcError`, when the node returns it.

## Building from source

```bash
# Build, run all the tests and copy the libraries to tool-web3/libs
./gradlew build

# Run the tool without installing it
./gradlew run --args="-a Token.json -o build/token"

# Test only the generated code
./gradlew ballerinaTest
```

The build uses the libraries of the installed Ballerina distribution, which it finds with `bal home`. Use `-PballerinaHome=<path>` to choose another one.

| Path | Contents |
|------|----------|
| `app/src/main/java` | The command, the ABI reader and the generator |
| `app/src/main/resources` | `utils.bal` and `signer.bal`, which are copied to the output |
| `app/src/test` | Tests for the generator (Java) and for the generated code (Ballerina) |
| `tool-web3` | The Ballerina tool package |

## Contributing

As an open-source project, Ballerina welcomes contributions from the community.

Check for [open issues](https://github.com/thil4n/ballerina-web3-tools/issues) that interest you, or submit a pull request. See the [contribution guidelines](https://github.com/ballerina-platform/ballerina-lang/blob/master/CONTRIBUTING.md) for details.

## Code of Conduct

All contributors are encouraged to read the [Ballerina Code of Conduct](https://ballerina.io/code-of-conduct).

## Useful Links

- [Discord](https://discord.gg/ballerinalang) — Chat with the community
- [Stack Overflow](https://stackoverflow.com/questions/tagged/ballerina) — Ask technical questions (`#ballerina`)
- [Ballerina Performance Benchmarks](https://github.com/ballerina-platform/ballerina-lang/blob/master/performance/benchmarks/summary.md)

## License

This project is licensed under the [Apache License 2.0](LICENSE).
