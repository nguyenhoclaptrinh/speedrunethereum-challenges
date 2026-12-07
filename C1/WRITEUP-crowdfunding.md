# Writeup: Challenge 1 - Crowdfunding App (SpeedRunEthereum)

## 1. Thông tin chung

- Challenge: `challenge-crowdfunding` (`create-eth@2.0.23`, Hardhat + Next.js App Router)
- Môi trường: WSL Ubuntu (Node `v22.22.1`, Yarn `4.13.0`, `hardhat-deploy@2.0.30`, `solc 0.8.20`)
- Hợp đồng: `CrowdFund.sol` (tự cài đặt) và `FundingRecipient.sol` (có sẵn)

## 2. Kết quả triển khai

- Frontend Vercel: https://nextjs-nu-eight-77.vercel.app
- Testnet contract URL (`CrowdFund`): https://sepolia.etherscan.io/address/0xf0202d735a7b7796b9bdc8ecb347aaf563396d5c
- Testnet contract URL (`FundingRecipient`): https://sepolia.etherscan.io/address/0xa8aada9ef20b75189110dd1f156f55aca9592325

## 3. Phân tích kiến trúc và cơ chế bảo mật

### 3.1. State Machine và điều kiện biên

`CrowdFund` vận hành theo mô hình gọi vốn có ngưỡng (`threshold = 1 ether`) và thời hạn (`deadline = block.timestamp + 30 seconds`):

1. **Giai đoạn góp vốn (`block.timestamp < deadline`):**
   - `contribute()` cộng dồn `balances[msg.sender] += msg.value` và phát `Contribution(msg.sender, msg.value)`.
   - `receive() external payable` chuyển tiếp trực tiếp tới `contribute()` để giao dịch gửi ETH thuần vào địa chỉ hợp đồng vẫn được ghi nhận số dư thay vì bị kẹt ngoài sổ cái `balances`.
   - `timeLeft()` trả `deadline - block.timestamp` khi còn hạn và `0` khi `block.timestamp >= deadline`, tránh phép trừ underflow.

2. **Giai đoạn kết thúc (`block.timestamp >= deadline`):**
   - `execute()` được bảo vệ bởi modifier `notCompleted` (kiểm tra `fundingRecipient.completed()`, revert `AlreadyCompleted()` nếu đã hoàn tất).
   - Nếu gọi trước hạn, `execute()` revert `TooEarly(deadline, block.timestamp)`.
   - Nếu `address(this).balance >= threshold`, toàn bộ số dư được chuyển sang `fundingRecipient.complete{ value: address(this).balance }()`, khóa vĩnh viễn đường rút tiền.
   - Ngược lại, `openToWithdraw` được bật lên `true` để mở luồng hoàn tiền.

### 3.2. Phòng chống Reentrancy trong `withdraw()`

Hàm `withdraw()` tuân thủ chặt mẫu **Checks-Effects-Interactions**:
1. **Checks:** Kiểm tra `notCompleted` và `if (!openToWithdraw) revert NotOpenToWithdraw();`.
2. **Effects:** Đọc `uint256 amount = balances[msg.sender];` và đặt `balances[msg.sender] = 0;` **trước** khi tương tác ngoại vi.
3. **Interactions:** Gửi ETH qua `(bool sent, ) = payable(msg.sender).call{ value: amount }("");` và revert `EthTransferFailed(msg.sender, amount)` nếu thất bại. Việc xóa `balances[msg.sender]` trước `call` triệt tiêu hoàn toàn khả năng gọi lồng `withdraw()` rút vượt số dư đóng góp.

## 4. Số liệu thực nghiệm (Unit Tests & Gas)

Kết quả chạy `yarn test` đạt **13/13** ca kiểm thử qua 4 checkpoint (`Checkpoint1` góp vốn, `Checkpoint2` hoàn tiền và chống rút hai lần, `Checkpoint3` state machine/deadline, `Checkpoint4` `receive()`):

| Hàm / Hạng mục | Min Gas | Avg Gas | Max Gas | Ghi chú |
| :--- | ---: | ---: | ---: | :--- |
| `contribute` | 27,865 | 43,410 | 44,965 | Lần đầu ghi storage slot mới tốn gas cao hơn |
| `execute` | 52,865 | 55,506 | 58,146 | Bao gồm nhánh `complete()` và nhánh mở `openToWithdraw` |
| `withdraw` | 33,171 | 36,696 | 37,871 | Xóa `balances[msg.sender]` hoàn lại gas refund |
| `Deployment` (`CrowdFund`) | 399,170 | 399,181 | 399,182 | Bytecode size: 1,381 bytes |

## 5. Kiểm chứng triển khai Sepolia

- Transaction deploy `FundingRecipient`: `0x44ba99864c1650e585eaaca2a82ade161aa05e2d63f9f51e9cae1d89bbe517d0` (đã verify trên Etherscan).
- Transaction deploy `CrowdFund`: `0x2812c9e16cc3dfbb8edcb30c06fb060210e0aac9434f9ed805f24fb08a3ba9ee` (đã verify trên Etherscan).
- Frontend Next.js cấu hình `targetNetworks: [chains.sepolia]`, bổ sung `"resolutions": { "@coinbase/cdp-sdk": "1.52.0" }` trong `packages/nextjs/package.json` và biên dịch thành công trên Vercel.
