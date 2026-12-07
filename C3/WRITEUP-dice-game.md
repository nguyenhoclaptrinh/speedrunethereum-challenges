# Writeup: Challenge 3 - Dice Game (SpeedRunEthereum)

## 1. Thông tin chung

- Challenge: `challenge-dice-game` (`create-eth@2.0.23`, Hardhat + Next.js App Router)
- Môi trường: WSL Ubuntu (Node `v22.22.1`, Yarn `4.13.0`, `hardhat-deploy@2.0.30`, `solc 0.8.30`)
- Hợp đồng: `DiceGame.sol` (mục tiêu bị khai thác) và `RiggedRoll.sol` (hợp đồng tấn công kế thừa `Ownable`)

## 2. Kết quả triển khai

- Frontend Vercel: https://challenge-dice-game-beta-three.vercel.app
- Testnet contract URL (`RiggedRoll`): https://sepolia.etherscan.io/address/0x9a8763b91c436cbf75db2de679e99b9763e0d8f7
- Testnet contract URL (`DiceGame`): https://sepolia.etherscan.io/address/0x3e73f6b3d781790ef0050347fe11653f4d69f909

## 3. Phân tích lỗ hổng và cơ chế khai thác

### 3.1. Nguyên nhân lỗ hổng trong `DiceGame.sol`

Hàm `DiceGame.rollTheDice()` yêu cầu mức cược tối thiểu `0.002 ether`, tính giá trị xúc xắc trong khoảng `0..15` bằng công thức:

```solidity
bytes32 prevHash = blockhash(block.number - 1);
bytes32 hash = keccak256(abi.encodePacked(prevHash, address(this), nonce));
uint256 roll = uint256(hash) % 16;
```

Người chơi chỉ thắng toàn bộ `prize` khi `roll <= 5` (xác suất 6/16 = 37.5%). Tuy nhiên, cả ba tham số đầu vào (`blockhash(block.number - 1)`, `address(diceGame)` và `diceGame.nonce()`) đều công khai on-chain và **bất biến trong suốt quá trình thực thi một giao dịch**.

### 3.2. Thiết kế `RiggedRoll.sol`

1. **Tiếp nhận vốn cược và tiền thưởng (`receive()`):**
   `receive() external payable {}` cho phép `RiggedRoll` nhận ETH cấp vốn ban đầu cũng như nhận tiền thưởng `prize` do `DiceGame` gửi về qua `msg.sender.call{ value: amount }("")`.

2. **Dự đoán trước và hoàn tác chọn lọc (`riggedRoll()`):**
   - Kiểm tra `address(this).balance >= 0.002 ether` (revert `NotEnoughETH(ROLL_AMOUNT, address(this).balance)` nếu thiếu vốn).
   - Tính lại chính xác `roll` với `prevHash = blockhash(block.number - 1)`, `address(diceGame)` và `diceGame.nonce()`.
   - Nếu `roll > 5`: chủ động `revert NotWinningRoll(roll);` — giao dịch bị hoàn tác nguyên tử, không chuyển `0.002 ether` cho `DiceGame` và không làm tăng `nonce`.
   - Nếu `roll <= 5`: gọi `diceGame.rollTheDice{ value: 0.002 ether }()`, đảm bảo 100% các giao dịch thực thi thành công đều trúng thưởng.

3. **Rút lợi nhuận (`withdraw(address _addr, uint256 _amount)`):**
   Gắn modifier `onlyOwner`, kiểm tra `_amount <= address(this).balance` (`InsufficientBalance(_amount, address(this).balance)`) và chuyển ETH qua `call` (`EthTransferFailed`).

### 3.3. Lưu ý vận hành trên Sepolia

Trong script `00_deploy_diceGame.ts`, `DiceGame` được nạp `0.005 ether` tiền thưởng ban đầu. Để gọi `riggedRoll()` trực tiếp trên giao diện Sepolia, cần gửi tối thiểu `0.002 ether` vào địa chỉ `RiggedRoll` (`0x9a8763b91c436cbf75db2de679e99b9763e0d8f7`); nếu block hiện tại cho `roll > 5`, giao dịch sẽ revert `NotWinningRoll` như thiết kế.

## 4. Số liệu thực nghiệm (Unit Tests & Gas)

Kết quả `yarn test` đạt **8/8** ca kiểm thử qua 3 checkpoint (`Checkpoint1` nhận ETH, `Checkpoint2` dự đoán thắng/revert khi thua, `Checkpoint3` rút tiền và kiểm tra vượt số dư):

| Hợp đồng / Hàm | Gas thực đo | Bytecode Size | Ghi chú |
| :--- | ---: | ---: | :--- |
| `DiceGame` (Deployment) | 316,880 | 1,190 bytes | Khởi tạo `prize = 10%` số dư |
| `RiggedRoll` (Deployment) | 472,654 | 1,708 bytes | Tham chiếu `DiceGame` + `Ownable` |
| `RiggedRoll.riggedRoll` | 93,966 | — | Trường hợp thắng (`roll <= 5`) và gọi `rollTheDice` |
| `RiggedRoll.withdraw` | 31,134 | — | Chỉ `owner()` rút được ETH |

## 5. Kiểm chứng triển khai Sepolia

- Transaction deploy `DiceGame`: `0x3092ebda1421912a04e8f360983ff07dab3656398e7ec8a248e2bde35bd292b1` (nạp `0.005 ETH` qua tx `0x7908b98821731cc9100e424fc9a585820542a6e1bee0c33d039b4f185412c916`).
- Transaction deploy `RiggedRoll`: `0x2d7a7cb0d01be09ce46bd93c8b4d7e218222dbd5e7c031c21e82fb3e8350893a`.
- Frontend Next.js cấu hình `targetNetworks: [chains.sepolia]` và đã deploy production trên Vercel.
