# Damn Vulnerable DeFi - Solutions

## How to test

1. Copy `.env.sample` to `.env` and set a mainnet RPC URL (Alchemy, Infura, etc.):
   ```
   MAINNET_FORKING_URL=https://eth-mainnet.g.alchemy.com/v2/YOUR_KEY
   ```

2. Install dependencies and compile:
   ```bash
   forge build
   ```

3. Run all 36 tests (18 challenges x 2 tests each):
   ```bash
   forge test
   ```

   For a specific challenge:
   ```bash
   forge test --mp test/<challenge-name>/<ChallengeName>.t.sol
   ```

> **Important**: Do not use the global `--fork-url` flag. Challenges that need mainnet forking handle it themselves via `vm.createSelectFork`.

![forgetest](image.png)
![frogetest2](image-1.png)
## Results: 36/36 PASS

| # | Challenge | Status |
|---|-----------|--------|
| 1 | Unstoppable | PASS |
| 2 | Naive Receiver | PASS |
| 3 | Truster | PASS |
| 4 | Side Entrance | PASS |
| 5 | The Rewarder | PASS |
| 6 | Selfie | PASS |
| 7 | Compromised | PASS |
| 8 | Puppet | PASS |
| 9 | Puppet V2 | PASS |
| 10 | Puppet V3 | PASS |
| 11 | Free Rider | PASS |
| 12 | Backdoor | PASS |
| 13 | Climber | PASS |
| 14 | Wallet Mining | PASS |
| 15 | ABI Smuggling | PASS |
| 16 | Shards | PASS |
| 17 | Withdrawal | PASS |
| 18 | Curvy Puppet | PASS |

## Challenge solutions

### 1. Unstoppable
The vault assumes its internal balance (`totalAssets`) matches the actual ERC20 token balance. By sending DVT directly to the vault (bypassing `deposit`), we break this invariant and the vault becomes unusable.

### 2. Naive Receiver
We use the forwarder to send a meta-transaction that calls `multicall` on the pool. We chain 10 flash loans that drain fees from the naive receiver, then a forged `withdraw` with the deployer's `msg.sender` encoded in the forwarder's calldata.

### 3. Truster
The pool's flash loan allows executing an arbitrary `functionCall`. We borrow 0 tokens but use the callback to call `token.approve(player, ...)`, then transfer all tokens.

### 4. Side Entrance
The pool tracks deposits and flash loans separately. We take a flash loan, deposit the borrowed amount (which repays the loan while crediting our balance), then withdraw everything.

### 5. The Rewarder
We claim rewards from multiple distributions in a single transaction by passing claims for all available tokens. Merkle proofs prove eligibility and allow withdrawing rewards to the recovery address.

### 6. Selfie
We use a DVT flash loan to temporarily gain enough voting power. We propose a governance action that calls `emergencyExit` to transfer the funds, wait for the delay, then execute.

### 7. Compromised
The oracle private keys are hidden in server data (hex-encoded then base64). With 2 out of 3 keys, we manipulate the NFT price: lower it to buy cheap, then raise it to sell high.

### 8. Puppet
The lending pool uses a Uniswap V1 spot oracle. We dump our DVT into the Uniswap pool to crash the price, reducing the required collateral to nearly zero, then borrow all DVT from the lending pool.

### 9. Puppet V2
Same principle as above but with Uniswap V2. We swap DVT for WETH on the router, crashing the DVT price in the pool. The lending pool uses the spot price, so the required collateral drops drastically.

### 10. Puppet V3
The lending pool uses a Uniswap V3 TWAP. We add ultra-thin liquidity (1e6 wei of WETH) at the widest possible range to allow the tick to reach extremes. Then we swap 110 DVT, crashing the price. After 110 seconds, the TWAP has dropped enough to borrow 1M DVT with minimal collateral.

### 11. Free Rider
The NFT marketplace has a bug: it pays the purchase price to the buyer instead of the seller. We take a flash swap on Uniswap to get ETH, buy the 6 NFTs (recovering our ETH on each purchase), transfer them to recovery, and repay the flash swap.

### 12. Backdoor
We create Safe wallets for the beneficiaries via `SafeProxyFactory`, injecting a `setup` that approves our DVT. The `SafeWalletRegistry` callback validates the creation, then we transfer the approved DVT.

### 13. Climber
The timelock executes before verifying the operation was scheduled. We submit a series of operations that: grant the PROPOSER role to our contract, set the delay to 0, upgrade the vault to a malicious implementation, and retroactively schedule these same operations.

### 14. Wallet Mining
We calculate the deployment nonce for the `SafeProxyFactory` and `MasterCopy` to predict addresses. We deploy contracts at the correct addresses, create a Safe wallet at the deposit address, and recover the tokens.

### 15. ABI Smuggling
The vault checks the selector at a fixed calldata offset, but `execute` uses a dynamic offset. We craft calldata where the selector visible to the vault is `withdraw` (authorized for the player), but the actual data points to `sweepFunds`.

### 16. Shards
The NFT fractional marketplace has a rounding bug. When buying a very small number of shards, the calculated price rounds to zero. We buy shards for free then cancel to recover the base payment, draining the marketplace.

### 17. Withdrawal
The L1 bridge processes withdrawals via an L2 message. We identify pending finalization txs, re-execute them to intercept the tokens, and redirect them to recovery.

### 18. Curvy Puppet
The lending contract uses `curvePool.get_virtual_price()` as an oracle for LP tokens. This value is vulnerable to a **read-only reentrancy**: during `remove_liquidity`, ETH is sent via a callback before the internal stETH balance is updated, temporarily inflating the virtual price (~4x with 250k stETH).

**Attack flow:**
1. Flash loan 250k wstETH from Aave V3
2. Unwrap to stETH, add as liquidity to the Curve pool
3. `remove_liquidity` sends ETH via `receive()` - VP is inflated
4. In the callback: liquidate all 3 positions (collateral value < borrow value * 1.75)
5. Exchange ETH -> stETH on Curve (favorable rate since pool is imbalanced)
6. Wrap to wstETH, repay the Aave V3 flash loan
7. Recovered DVT + LP + WETH sent back to treasury

## Disclaimer

All code, practices and patterns in this repository are DAMN VULNERABLE and for educational purposes only.

DO NOT USE IN PRODUCTION.
