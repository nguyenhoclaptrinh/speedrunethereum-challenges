# Writeup: Challenge DEX - SpeedRunEthereum

## 1. Thông tin chung

- Challenge: DEX, AMM constant product `x * y = k` trên SpeedRunEthereum
- Framework: Hardhat, Scaffold-ETH 2 (create-eth 2.0.23)
- Môi trường: Linux, Node v24.18.0, Yarn 4.13.0, Git 2.53.0
- Contract: Balloons (ERC-20 có sẵn, mint 1000 BAL cho deployer) và DEX (tự code)
- Frontend: Next.js App Router, trang `/dex` và `/events`

## 2. Kết quả nộp bài

- URL đã triển khai: https://challenge-dex-two-delta.vercel.app
- URL hợp đồng testnet: https://sepolia.etherscan.io/address/0x3ef40b30917c67b4458aea3c57ce855a2e5064cd

## 3. Tổng quan giải pháp

DEX giữ reserves ETH và BAL trong contract. Giá swap theo constant product, phí 0.3%:

```
yOutput = yReserves * xInput * 997 / (xReserves * 1000 + xInput * 997)
```

Hệ số 997/1000 là phần còn lại sau khi trừ phí cho LP. Nhân trước khi chia vì Solidity không có số thập phân.

## 4. Quá trình làm theo checkpoint

### Checkpoint 0: Environment

Tạo project bằng `npx create-eth@2.0.23 -e challenge-dex challenge-dex -s hardhat`. Chạy `yarn chain`, `yarn deploy`, `yarn start` rồi mở `http://localhost:3000`.

### Checkpoint 1: Cấu trúc

Tab Debug Contracts hiện Balloons và DEX. Trang `/dex` báo lỗi cho tới khi code xong các hàm.

### Checkpoint 2: Reserves và init

`init` chỉ chạy khi `totalLiquidity == 0`, gọi lần hai thì revert `DexAlreadyInitialized`. Hàm đặt `totalLiquidity = address(this).balance` (đã gồm `msg.value`), gán toàn bộ LP cho người init, kéo token bằng `transferFrom` và revert `TokenTransferFailed` nếu thất bại. `getLiquidity` trả LP của một địa chỉ.

### Checkpoint 3: Price

`price` áp công thức trên. Với reserves 1 triệu ETH và 1 triệu token, swap 1000 ETH nhận gần 996 token do phí và trượt giá.

### Checkpoint 4: Swap

`ethToToken` revert `InvalidEthAmount` khi `msg.value == 0`, tính output từ reserves trước khi cộng ETH vào, chuyển token và phát `EthToTokenSwap`.

`tokenToEth` revert `InvalidTokenAmount` khi input bằng 0, kiểm tra `balanceOf` và `allowance` (revert `InsufficientTokenBalance`, `InsufficientTokenAllowance`), kéo token vào contract, gửi ETH bằng `call` và phát `TokenToEthSwap`.

### Checkpoint 5: Liquidity

`deposit` tính `tokenDeposit = msg.value * tokenReserve / ethReserve + 1` và `liquidityMinted = msg.value * totalLiquidity / ethReserve`; cộng 1 wei để bù phần chia nguyên làm tròn xuống. Hàm kiểm tra balance, allowance, kéo token rồi phát `LiquidityProvided`.

`withdraw` revert `InsufficientLiquidity` khi người gọi thiếu LP, trả ETH và token theo `amount * reserve / totalLiquidity`, phát `LiquidityRemoved`.

Kết quả `yarn test`:

```
      ✔ Checkpoint2: totalLiquidity starts at 0 and init sets it to msg.value (45ms)
      ✔ Checkpoint2: init reverts on second call with DexAlreadyInitialized
      ✔ Checkpoint2: getLiquidity returns the LP balance for an address
      ✔ Checkpoint3: calculates price correctly (includes 0.3% fee)
      ✔ Checkpoint4: ethToToken reverts on 0 ETH with InvalidEthAmount
      ✔ Checkpoint4: ethToToken emits EthToTokenSwap and transfers tokens
      ✔ Checkpoint4: tokenToEth reverts on 0 tokens with InvalidTokenAmount
      ✔ Checkpoint4: tokenToEth emits TokenToEthSwap and transfers ETH out
      ✔ Checkpoint5: deposit reverts on 0 ETH with InvalidEthAmount
      ✔ Checkpoint5: deposit increases totalLiquidity and emits LiquidityProvided
      ✔ Checkpoint5: withdraw reverts if sender lacks liquidity (InsufficientLiquidity)
      ✔ Checkpoint5: withdraw emits LiquidityRemoved and decreases totalLiquidity
  12 passing (557ms)
```

### Checkpoint 6: Deploy contract

Deploy script init pool 0.02 ETH + 0.02 BAL ngay khi deploy (approve 100 BAL rồi gọi `init`). Deployer tạo bằng `yarn generate` và nạp Sepolia ETH từ faucet.

Deploy bằng `yarn deploy --network sepolia`. DEX ở `0x3ef40b30917c67b4458aea3c57ce855a2e5064cd`, tx deploy `0x229867f256eff46b61ed6f211a3527bae2c9f3f0eef1dc17517c4ed3892d8fd7`. `totalLiquidity` sau init là 20000000000000000.

### Checkpoint 7: Ship frontend

`scaffold.config.ts` đặt `targetNetworks: [chains.sepolia]` và `burnerWalletMode: "allNetworks"`, sau đó deploy bằng `yarn vercel:login`, `yarn vercel`, `yarn vercel --prod`.

Kết quả: https://challenge-dex-two-delta.vercel.app

### Checkpoint 8: Verify contract

`yarn verify --network sepolia` báo DEX đã verify; source đọc được trên Etherscan ở mục 2.

## 5. Kiểm chứng

`yarn test` pass 12/12. Pool trên Sepolia có `totalLiquidity` = 20000000000000000. Bundle frontend trên Vercel trỏ `chains.sepolia` và đúng địa chỉ DEX.
