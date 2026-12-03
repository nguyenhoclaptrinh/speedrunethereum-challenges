# Writeup: Challenge Dice Game - SpeedRunEthereum

## 1. Thông tin chung

- Challenge: Dice Game trên SpeedRunEthereum (`challenge-dice-game`)
- Framework: Hardhat, Scaffold-ETH 2 (`create-eth@2.0.23`)
- Môi trường: WSL Ubuntu (Linux), Node v22.22.1, Yarn 4.13.0, Git 2.53.0
- Contract: `DiceGame` (có sẵn) và `RiggedRoll` (tự cài đặt, kế thừa `Ownable`)
- Frontend: Next.js App Router, trang `/dice`

## 2. Kết quả nộp bài

- URL đã triển khai: https://challenge-dice-game-beta-three.vercel.app
- URL hợp đồng testnet (`RiggedRoll`): https://sepolia.etherscan.io/address/0x9a8763b91c436cbf75db2de679e99b9763e0d8f7
- URL hợp đồng `DiceGame`: https://sepolia.etherscan.io/address/0x3e73f6b3d781790ef0050347fe11653f4d69f909

## 3. Tổng quan giải pháp

`DiceGame.rollTheDice()` tính kết quả ngẫu nhiên giả từ `keccak256(abi.encodePacked(blockhash(block.number - 1), address(this), nonce)) % 16` và trao thưởng khi `roll <= 5`. Vì toàn bộ dữ liệu đầu vào đều công khai và có thể tính trong cùng block giao dịch, `RiggedRoll` tính trước `roll` với cùng công thức rồi mới gọi `diceGame.rollTheDice{ value: 0.002 ether }()` khi chắc chắn thắng (`roll <= 5`); nếu `roll > 5`, hàm revert `NotWinningRoll(roll)`.

## 4. Quá trình làm theo checkpoint

### Checkpoint 0: Environment

Khởi tạo project bằng `npx create-eth@2.0.23 -e challenge-dice-game challenge-dice-game -s hardhat`. Ghim `hardhat-deploy@2.0.30` để tương thích `rocketh@0.19.20`.

### Checkpoint 1: Receiving ETH

Thêm `receive() external payable {}` vào `RiggedRoll` để hợp đồng nhận được ETH vốn cược và tiền thưởng từ `DiceGame`.

### Checkpoint 2: Predicting Randomness

`riggedRoll()` kiểm tra số dư `>= 0.002 ether` (revert `NotEnoughETH`), tính `prevHash = blockhash(block.number - 1)`, băm cùng `address(diceGame)` và `diceGame.nonce()`, lấy `% 16`. Nếu `roll > 5` thì revert `NotWinningRoll(roll)`, ngược lại gọi `diceGame.rollTheDice{ value: 0.002 ether }()`.

### Checkpoint 3: Withdrawing Funds

`withdraw(address _addr, uint256 _amount)` gắn `onlyOwner`, kiểm tra `_amount <= address(this).balance` (revert `InsufficientBalance`) và chuyển ETH qua `call` (revert `EthTransferFailed` nếu thất bại).

Kết quả `yarn test`:

```
  🚩 Challenge: 🎲 Dice Game
    Checkpoint1: Receiving ETH
      ✔ Checkpoint1: Should accept ETH transfers
    Checkpoint2: 🔑 Rigged Contract
      ✔ Checkpoint2: Should deploy contracts
      ✔ Checkpoint2: Should revert if balance is less than 0.002 ethers
      ✔ Checkpoint2: Should transfer sufficient eth to RiggedRoll
      ✔ Checkpoint2: Should call diceGame.rollTheDice for a roll <= 5
      ✔ Checkpoint2: Should not call diceGame.rollTheDice for a roll > 5
    Checkpoint3: 💵 Where's my money?!?
      ✔ Checkpoint3: Should withdraw funds
      ✔ Checkpoint3: Should revert withdraw when amount exceeds contract balance

  8 passing (2s)
```

### Deploy, Verify và Ship Frontend

- Deploy Sepolia:
  - `DiceGame`: `0x3e73f6b3d781790ef0050347fe11653f4d69f909` (tx `0x3092ebda1421912a04e8f360983ff07dab3656398e7ec8a248e2bde35bd292b1`, nạp khởi tạo 0.005 ETH)
  - `RiggedRoll`: `0x9a8763b91c436cbf75db2de679e99b9763e0d8f7` (tx `0x2d7a7cb0d01be09ce46bd93c8b4d7e218222dbd5e7c031c21e82fb3e8350893a`)
- `packages/nextjs/scaffold.config.ts` trỏ `targetNetworks: [chains.sepolia]`; bổ sung `"resolutions": { "@coinbase/cdp-sdk": "1.52.0" }` vào `packages/nextjs/package.json` và ship Vercel tại https://challenge-dice-game-beta-three.vercel.app.

## 5. Kiểm chứng

`yarn test` pass 8/8; frontend production trên Vercel build thành công và trỏ đúng `chains.sepolia`.
