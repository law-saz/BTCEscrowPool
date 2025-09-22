# BTCEscrowPool

BTCEscrowPool is a cross-chain AMM liquidity pool combining Bitcoin custody with Stacks escrow functionality. This smart contract enables decentralized trading between Bitcoin and STX tokens with automated market making capabilities while providing secure escrow services for cross-chain Bitcoin transactions.

## Features

- **Automated Market Making (AMM)**: Constant product formula-based liquidity pool for STX/BTC trading
- **Cross-Chain Bitcoin Escrow**: Secure escrow system for Bitcoin transactions with STX collateral
- **Liquidity Provision**: Add and remove liquidity to earn trading fees
- **Pool Token System**: ERC-20 compatible pool tokens representing liquidity provider shares
- **Fee Collection**: 0.3% trading fees distributed to liquidity providers
- **Emergency Controls**: Owner-controlled pause functionality for security
- **Slippage Protection**: Minimum output guarantees for all operations
- **Expiry Management**: Time-based escrow expiration with automatic refunds

## Technical Specifications

- **Blockchain**: Stacks (STX)
- **Language**: Clarity v2
- **Epoch**: 2.5
- **Fee Structure**: 0.3% (30 basis points) on swaps
- **Minimum Liquidity**: 1000 units to prevent division by zero
- **Maximum User Escrows**: 50 per user
- **Token Standard**: Fungible Token (FT) for pool shares

## Architecture Overview

The contract consists of three main components:

1. **AMM Pool**: Manages STX/BTC liquidity and automated market making
2. **Escrow System**: Handles cross-chain Bitcoin transactions with STX collateral
3. **Governance**: Owner controls and emergency functions

## Installation

### Prerequisites

- [Clarinet](https://github.com/hirosystems/clarinet) v2.0+
- [Node.js](https://nodejs.org/) v18+
- [Stacks CLI](https://docs.stacks.co/stacks-cli)

### Setup

1. Clone the repository:
```bash
git clone <repository-url>
cd BTCEscrowPool
```

2. Install dependencies:
```bash
cd BTCEscrowPool_contract
npm install
```

3. Run tests:
```bash
npm test
```

4. Build and check contracts:
```bash
clarinet check
```

## Usage Examples

### Initialize Pool (Owner Only)

```clarity
;; Initialize pool with 1000 STX and 100 BTC equivalent
(contract-call? .BTCEscrowPool initialize-pool u1000000000 u10000000000)
```

### Add Liquidity

```clarity
;; Add 500 STX and 50 BTC with minimum 450 liquidity tokens expected
(contract-call? .BTCEscrowPool add-liquidity u500000000 u5000000000 u450000000)
```

### Remove Liquidity

```clarity
;; Remove 100 liquidity tokens, expecting minimum 90 STX and 9 BTC
(contract-call? .BTCEscrowPool remove-liquidity u100000000 u90000000 u900000000)
```

### Create Bitcoin Escrow

```clarity
;; Create escrow for 1 BTC worth 10 STX, expires in 1000 blocks
(contract-call? .BTCEscrowPool create-btc-escrow u100000000 u10000000000 u1000 none)
```

### Complete Bitcoin Escrow

```clarity
;; Complete escrow with Bitcoin transaction proof
(contract-call? .BTCEscrowPool complete-btc-escrow u1 0x<bitcoin-txid>)
```

## Contract Functions Documentation

### Public Functions

#### Pool Management

- **`initialize-pool(initial-stx: uint, initial-btc: uint)`**
  - Initializes the liquidity pool with initial reserves
  - Owner only function
  - Returns: `(response bool uint)`

- **`add-liquidity(stx-amount: uint, btc-amount: uint, min-liquidity: uint)`**
  - Adds liquidity to the pool and mints pool tokens
  - Returns: `(response uint uint)` (liquidity tokens minted)

- **`remove-liquidity(liquidity-amount: uint, min-stx: uint, min-btc: uint)`**
  - Burns pool tokens and returns underlying assets
  - Returns: `(response {stx-amount: uint, btc-amount: uint} uint)`

#### Escrow System

- **`create-btc-escrow(btc-amount: uint, stx-amount: uint, expiry-blocks: uint, recipient: (optional principal))`**
  - Creates a new Bitcoin escrow with STX collateral
  - Returns: `(response uint uint)` (escrow ID)

- **`complete-btc-escrow(escrow-id: uint, bitcoin-txid: (buff 32))`**
  - Completes an escrow with Bitcoin transaction proof
  - Returns: `(response bool uint)`

- **`cancel-expired-escrow(escrow-id: uint)`**
  - Cancels an expired escrow and refunds STX
  - Returns: `(response bool uint)`

#### Administration

- **`set-paused(pause: bool)`**
  - Emergency pause/unpause functionality (owner only)
  - Returns: `(response bool uint)`

### Read-Only Functions

- **`get-reserves()`**: Returns current pool reserves and total liquidity
- **`get-user-liquidity(user: principal)`**: Returns user's liquidity token balance
- **`get-pool-token-balance(user: principal)`**: Returns user's pool token balance
- **`get-escrow(escrow-id: uint)`**: Returns escrow details
- **`get-user-escrows(user: principal)`**: Returns list of user's escrow IDs
- **`get-swap-output(input-amount: uint, input-reserve: uint, output-reserve: uint)`**: Calculates swap output with fees
- **`is-pool-initialized()`**: Returns pool initialization status
- **`is-paused()`**: Returns contract pause status
- **`get-next-escrow-id()`**: Returns next available escrow ID

## Deployment Guide

### Testnet Deployment

1. Configure testnet settings in `settings/Testnet.toml`
2. Deploy using Clarinet:
```bash
clarinet deployments generate --testnet
clarinet deployments apply --testnet
```

### Mainnet Deployment

1. Configure mainnet settings in `settings/Mainnet.toml`
2. Ensure thorough testing on testnet
3. Deploy to mainnet:
```bash
clarinet deployments generate --mainnet
clarinet deployments apply --mainnet
```

### Post-Deployment Setup

1. Initialize the pool with initial liquidity:
```bash
stx call_contract_func <contract-address> BTCEscrowPool initialize-pool <initial-stx> <initial-btc>
```

## Security Considerations

### Access Controls
- **Owner Privileges**: Pool initialization and emergency pause
- **User Permissions**: Standard users can add/remove liquidity and create escrows
- **Time Locks**: Escrow expiration provides automatic refund mechanism

### Risk Factors
- **Bitcoin Verification**: Current implementation trusts escrow completion calls (requires oracle integration for production)
- **Slippage Protection**: All operations include minimum output parameters
- **Liquidity Constraints**: Minimum liquidity prevents zero-division attacks
- **Emergency Pause**: Owner can halt operations in case of security issues

### Best Practices
- Always use slippage protection parameters
- Verify escrow parameters before creation
- Monitor escrow expiration times
- Keep small amounts in escrow initially for testing

### Known Limitations
- Bitcoin transaction verification is not implemented (placeholder for oracle integration)
- Maximum 50 escrows per user
- No governance token or DAO functionality
- Fixed fee structure (0.3%)

## Testing

Run the test suite:
```bash
npm test
```

Run tests with coverage:
```bash
npm run test:report
```

Watch mode for development:
```bash
npm run test:watch
```

## Error Codes

| Code | Description |
|------|-------------|
| 100  | Owner only operation |
| 101  | Not authorized |
| 102  | Insufficient balance |
| 103  | Insufficient liquidity |
| 104  | Slippage too high |
| 105  | Invalid amount |
| 106  | Pool not initialized |
| 107  | Pool already initialized |
| 108  | Escrow not found |
| 109  | Escrow expired |
| 110  | Escrow already completed |

## Contributing

1. Fork the repository
2. Create a feature branch
3. Add tests for new functionality
4. Ensure all tests pass
5. Submit a pull request

## License

This project is licensed under the ISC License.

## Disclaimer

This software is provided "as is" without warranty. Use at your own risk. Always conduct thorough testing before deploying to mainnet.