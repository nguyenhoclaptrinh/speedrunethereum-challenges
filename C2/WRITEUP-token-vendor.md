# Writeup: Challenge Token Vendor - SpeedRunEthereum

## 1. Thông tin chung

- Challenge: Token Vendor trên SpeedRunEthereum (`challenge-token-vendor`)
- Framework: Hardhat, Scaffold-ETH 2 (`create-eth@2.0.23`)
- Môi trường: WSL Ubuntu (Linux), Node v22.22.1, Yarn 4.13.0, Git 2.53.0
- Contract: `YourToken` (ERC-20) và `Vendor` (máy bán/mua lại token, kế thừa `Ownable`)
- Frontend: Next.js App Router, trang `/token-vendor` và `/events`

## 2. Kết quả nộp bài

- URL đã triển khai: https://challenge-token-vendor-zeta.vercel.app
- URL hợp đồng testnet (`Vendor`): https://sepolia.etherscan.io/address/0xfc92bf641f1f420145f764f8a98348129009c16f
- URL hợp đồng `YourToken`: https://sepolia.etherscan.io/address/0x57d82a9ba4539599fdc9de1f4eb0c9397cf5783f

## 3. Tổng quan giải pháp

`YourToken` mint nguồn cung ban đầu `1000 * 10^18` token cho deployer. Deploy script chuyển tồn kho token sang `Vendor`.

- `buyTokens()` nhận ETH và chuyển `msg.value * tokensPerEth` (`tokensPerEth = 100`) token cho người mua.
- `sellTokens(uint256 amount)` dùng mẫu `approve` + `transferFrom` để kéo token từ người bán vào `Vendor`, sau đó trả `amount / tokensPerEth` ETH qua `call`.
- `withdraw()` giới hạn `onlyOwner` để chủ sở hữu rút ETH từ `Vendor`.

## 4. Quá trình làm theo checkpoint

### Checkpoint 0: Environment

Khởi tạo project bằng `npx create-eth@2.0.23 -e challenge-token-vendor challenge-token-vendor -s hardhat`. Ghim `hardhat-deploy@2.0.30` để tương thích `rocketh@0.19.20`.

### Checkpoint 1: ERC-20 Token

`YourToken` kế thừa OpenZeppelin `ERC20`, mint `1000 ether` cho `msg.sender` trong constructor.

### Checkpoint 2: Vendor Buy Tokens

`buyTokens()` kiểm tra `msg.value > 0` (revert `InvalidEthAmount`), tính `amountOfTokens = msg.value * tokensPerEth`, kiểm tra tồn kho `Vendor` (revert `InsufficientVendorTokenBalance`), chuyển token và phát `BuyTokens`.

### Checkpoint 3: Ownable và Withdraw

`Vendor` kế thừa `Ownable(msg.sender)`. `withdraw()` kiểm tra `onlyOwner`, chuyển toàn bộ `address(this).balance` tới `owner()` và revert `EthTransferFailed` nếu thất bại.

### Checkpoint 4: Vendor Buyback

`sellTokens(uint256 tokenAmountToSell)` revert `InvalidTokenAmount` nếu bằng `0`, kiểm tra `address(this).balance >= ethAmountToTransfer` (`InsufficientVendorEthBalance`), gọi `transferFrom` rồi gửi ETH và phát `SellTokens`.

Kết quả `yarn test`:

```
  🚩 Challenge: 🏵 Token Vendor 🤖
    Checkpoint1: 🏵 Your Token (ERC20 mint + transfer)
      ✔ Checkpoint1: mints exactly 1000 tokens (18 decimals) to the deployer
      ✔ Checkpoint1: can transfer tokens and balanceOf updates correctly
    Checkpoint2: ⚖️ Vendor buyTokens()
      ✔ Checkpoint2: tokensPerEth constant is 100
      ✔ Checkpoint2: buyTokens reverts on 0 ETH with InvalidEthAmount
      ✔ Checkpoint2: can buy 10 tokens for 0.1 ETH (and emits BuyTokens)
      ✔ Checkpoint2: reverts if Vendor does not have enough tokens (InsufficientVendorTokenBalance)
    Checkpoint3: 👑 Ownable + withdraw()
      ✔ Checkpoint3: deployer is the owner
      ✔ Checkpoint3: only owner can withdraw (non-owner is rejected)
      ✔ Checkpoint3: withdraw sends all ETH in Vendor to the owner
      ✔ Checkpoint3: withdraw reverts with EthTransferFailed if the owner can't receive ETH
    Checkpoint4: 🤔 Vendor buyback (sellTokens + approve)
      ✔ Checkpoint4: sellTokens rejects amount == 0 (InvalidTokenAmount)
      ✔ Checkpoint4: sellTokens reverts if Vendor lacks ETH liquidity (InsufficientVendorEthBalance)
      ✔ Checkpoint4: approve + sellTokens returns correct ETH (and emits SellTokens)

  13 passing (4s)
```

### Deploy, Verify và Ship Frontend

- Deploy Sepolia:
  - `YourToken`: `0x57d82a9ba4539599fdc9de1f4eb0c9397cf5783f` (tx `0xf75a2c94bb1f0ce52f94a5adf3c42133bf22b809357206153e3ba6d56b9f64c3`)
  - `Vendor`: `0xfc92bf641f1f420145f764f8a98348129009c16f` (tx `0x9e1455313cb5977d3a4cca06c076248b017666b01dcc4be6031d81c3f3e4a67d`)
- `yarn verify --network sepolia`: cả `Vendor` và `YourToken` đều đã verify trên Sepolia Etherscan.
- `packages/nextjs/scaffold.config.ts` trỏ `targetNetworks: [chains.sepolia]`; bổ sung `"resolutions": { "@coinbase/cdp-sdk": "1.52.0" }` vào `packages/nextjs/package.json` và ship Vercel tại https://challenge-token-vendor-zeta.vercel.app.

## 5. Kiểm chứng

`yarn test` pass 13/13; hai contract đã verify trên Sepolia Etherscan; frontend production trên Vercel build thành công và trỏ đúng `chains.sepolia`.
