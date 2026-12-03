# Writeup: Challenge Crowdfunding App - SpeedRunEthereum

## 1. Thông tin chung

- Challenge: Crowdfunding App trên SpeedRunEthereum (`challenge-crowdfunding`)
- Framework: Hardhat, Scaffold-ETH 2 (`create-eth@2.0.23`)
- Môi trường: WSL Ubuntu (Linux), Node v22.22.1, Yarn 4.13.0, Git 2.53.0
- Contract: `FundingRecipient` (có sẵn) và `CrowdFund` (tự cài đặt)
- Frontend: Next.js App Router, trang `/crowdfund` và `/contributions`

## 2. Kết quả nộp bài

- URL đã triển khai: https://nextjs-nu-eight-77.vercel.app
- URL hợp đồng testnet (`CrowdFund`): https://sepolia.etherscan.io/address/0xf0202d735a7b7796b9bdc8ecb347aaf563396d5c
- URL hợp đồng `FundingRecipient`: https://sepolia.etherscan.io/address/0xa8aada9ef20b75189110dd1f156f55aca9592325

## 3. Tổng quan giải pháp

`CrowdFund` nhận ETH góp vốn từ nhiều người dùng với ngưỡng mục tiêu `threshold = 1 ether` và thời hạn `deadline = block.timestamp + 30 seconds`.

- Nếu tổng số dư đạt `>= threshold` sau khi qua `deadline`, bất kỳ ai gọi `execute()` sẽ chuyển toàn bộ ETH sang `FundingRecipient.complete()`.
- Nếu không đạt `threshold` sau `deadline`, `execute()` mở cờ `openToWithdraw = true`, cho phép từng contributor gọi `withdraw()` rút lại đúng số dư `balances[msg.sender]` theo mẫu Checks-Effects-Interactions.

## 4. Quá trình làm theo checkpoint

### Checkpoint 0: Environment

Khởi tạo project bằng `npx create-eth@2.0.23 -e challenge-crowdfunding challenge-crowdfunding -s hardhat`. Ghim `hardhat-deploy@2.0.30` để tương thích với `rocketh@0.19.20`.

### Checkpoint 1: Contributing

Hàm `contribute()` cộng dồn `balances[msg.sender] += msg.value` và phát event `Contribution(msg.sender, msg.value)`.

### Checkpoint 2: Withdrawing Funds

Hàm `withdraw()` gắn modifier `notCompleted`, kiểm tra `openToWithdraw` (revert `NotOpenToWithdraw()` nếu chưa mở), đặt `balances[msg.sender] = 0` trước khi chuyển ETH qua `call` (revert `EthTransferFailed` nếu thất bại).

### Checkpoint 3: State Machine và Timing

`timeLeft()` trả `0` khi `block.timestamp >= deadline`, ngược lại trả `deadline - block.timestamp`. `execute()` revert `TooEarly` nếu chưa qua `deadline`, và gắn `notCompleted` để chặn gọi lại sau khi đã hoàn tất.

### Checkpoint 4: Receive Function

`receive() external payable` gọi thẳng `contribute()` để người dùng gửi ETH trực tiếp tới địa chỉ contract vẫn được ghi nhận số dư và phát event.

Kết quả `yarn test`:

```
  🚩 Challenge: 📣 Crowdfunding App
    CrowdFund
      Checkpoint 1: 🤝 Contributing 💵
        ✔ Checkpoint1: balances should go up when you contribute()
        ✔ Checkpoint1: should emit a Contribution event with contributor + amount
        ✔ Checkpoint1: should accumulate multiple contributions from the same user
        ✔ Checkpoint1: should track balances independently per contributor
        ✔ Checkpoint1: contract ETH balance should increase when someone contributes
      Checkpoint 2: 📤 Withdrawing Funds
        ✔ Checkpoint2: withdraw should revert with NotOpenToWithdraw() when withdrawals are not open
        ✔ Checkpoint2: withdraw should send your full balance and zero-out your recorded balance
        ✔ Checkpoint2: withdrawing twice should not let you withdraw more than you contributed
      Checkpoint 3: 🔬 State Machine / Timing ⏱
        ✔ Checkpoint3: execute() should revert with TooEarly() if called before the deadline
        ✔ Checkpoint3: timeLeft should decrease as time moves forward (until it hits 0)
        ✔ Checkpoint3: if enough is contributed and time has passed, execute() should complete()
        ✔ Checkpoint3: if not enough is contributed and time has passed, execute() should enable withdraw
      Checkpoint 4: 💵 Receive Function / UX 🙎
        ✔ Checkpoint4: sending ETH directly to the contract should behave like contribute()

  13 passing (3s)
```

### Deploy, Verify và Ship Frontend

- Deploy Sepolia:
  - `FundingRecipient`: `0xa8aada9ef20b75189110dd1f156f55aca9592325` (tx `0x44ba99864c1650e585eaaca2a82ade161aa05e2d63f9f51e9cae1d89bbe517d0`)
  - `CrowdFund`: `0xf0202d735a7b7796b9bdc8ecb347aaf563396d5c` (tx `0x2812c9e16cc3dfbb8edcb30c06fb060210e0aac9434f9ed805f24fb08a3ba9ee`)
- `yarn verify --network sepolia`: cả `CrowdFund` và `FundingRecipient` đều đã verify trên Sepolia Etherscan.
- `packages/nextjs/scaffold.config.ts` trỏ `targetNetworks: [chains.sepolia]`; bổ sung `"resolutions": { "@coinbase/cdp-sdk": "1.52.0" }` vào `packages/nextjs/package.json` và ship Vercel tại https://nextjs-nu-eight-77.vercel.app.

## 5. Kiểm chứng

`yarn test` pass 13/13; hai contract đã verify trên Sepolia Etherscan; frontend production trên Vercel build thành công và trỏ đúng `chains.sepolia`.
