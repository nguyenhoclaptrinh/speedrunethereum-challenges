# Writeup: Challenge 2 - Token Vendor (SpeedRunEthereum)

## 1. Thông tin chung

- Challenge: `challenge-token-vendor` (`create-eth@2.0.23`, Hardhat + Next.js App Router)
- Môi trường: WSL Ubuntu (Node `v22.22.1`, Yarn `4.13.0`, `hardhat-deploy@2.0.30`)
- Hợp đồng: `YourToken.sol` (ERC-20) và `Vendor.sol` (kế thừa `Ownable`)

## 2. Kết quả triển khai

- Frontend Vercel: https://challenge-token-vendor-zeta.vercel.app
- Testnet contract URL (`Vendor`): https://sepolia.etherscan.io/address/0xfc92bf641f1f420145f764f8a98348129009c16f
- Testnet contract URL (`YourToken`): https://sepolia.etherscan.io/address/0x57d82a9ba4539599fdc9de1f4eb0c9397cf5783f

## 3. Phân tích kiến trúc và cơ chế vận hành

### 3.1. Phát hành token và phân bổ tồn kho

`YourToken` kế thừa OpenZeppelin `ERC20` và mint cố định `1000 * 10^18` đơn vị (18 decimals) cho deployer trong constructor. Khi chạy script `01_deploy_vendor.ts`, hợp đồng `Vendor` được khởi tạo với địa chỉ `YourToken` và nhận toàn bộ nguồn cung ban đầu để làm tồn kho bán hàng theo tỷ giá hằng số `tokensPerEth = 100`.

### 3.2. Luồng mua (`buyTokens`) và bán lại (`sellTokens`)

1. **Mua token (`buyTokens()`):**
   - Kiểm tra `msg.value > 0` (revert `InvalidEthAmount()` nếu bằng 0).
   - Tính `amountOfTokens = msg.value * tokensPerEth`. Vì cả ETH và `YourToken` đều dùng 18 decimals, phép nhân trực tiếp giữ nguyên độ chính xác ở đơn vị wei.
   - Kiểm tra `yourToken.balanceOf(address(this)) >= amountOfTokens` (revert `InsufficientVendorTokenBalance(vendorBalance, amountOfTokens)`), chuyển token qua `transfer` và phát `BuyTokens(msg.sender, msg.value, amountOfTokens)`.

2. **Bán lại token (`sellTokens(uint256 tokenAmountToSell)`):**
   - Khác với ETH có thể đính kèm trực tiếp vào giao dịch (`msg.value`), hợp đồng `Vendor` không thể tự lấy ERC-20 từ ví người dùng. Do đó quy trình bắt buộc 2 bước: người dùng gọi `YourToken.approve(vendorAddress, amount)` trước, sau đó gọi `Vendor.sellTokens(amount)`.
   - `sellTokens()` kiểm tra `tokenAmountToSell > 0` (`InvalidTokenAmount()`), tính `ethAmountToTransfer = tokenAmountToSell / tokensPerEth`, kiểm tra thanh khoản ETH của `Vendor` (`InsufficientVendorEthBalance(vendorEthBalance, ethAmountToTransfer)`), kéo token vào bằng `transferFrom` rồi trả ETH qua `call` (revert `EthTransferFailed` nếu thất bại) và phát `SellTokens`.

3. **Kiểm soát truy cập (`withdraw()`):**
   - Kế thừa `Ownable(msg.sender)`, chỉ `owner()` mới rút được toàn bộ ETH tích lũy trong `Vendor`; các địa chỉ khác gọi sẽ bị revert bởi `OwnableUnauthorizedAccount`.

## 4. Số liệu thực nghiệm (Unit Tests & Gas)

Kết quả `yarn test` đạt **13/13** ca kiểm thử qua 4 checkpoint (`Checkpoint1` ERC-20 mint/transfer, `Checkpoint2` `buyTokens`, `Checkpoint3` `Ownable` & `withdraw`, `Checkpoint4` `approve` + `sellTokens`):

| Hợp đồng / Hàm | Avg Gas | Bytecode Size | Ghi chú |
| :--- | ---: | ---: | :--- |
| `YourToken` (Deployment) | 544,524 | 1,785 bytes | Mint `1000 ether` trong constructor |
| `YourToken.approve` | 46,361 | — | Cấp hạn mức trước khi gọi `sellTokens` |
| `YourToken.transfer` | 48,422 | — | Chuyển token giữa tài khoản / Vendor |
| `Vendor` (Deployment) | 513,366 | 2,004 bytes | Tham chiếu `YourToken` + `Ownable` |
| `Vendor.buyTokens` | 56,841 | — | Chuyển ERC-20 + phát `BuyTokens` |
| `Vendor.sellTokens` | 42,070 | — | `transferFrom` + chuyển ETH qua `call` |
| `Vendor.withdraw` | 30,296 | — | Rút toàn bộ ETH về `owner()` |

## 5. Kiểm chứng triển khai Sepolia

- Transaction deploy `YourToken`: `0xf75a2c94bb1f0ce52f94a5adf3c42133bf22b809357206153e3ba6d56b9f64c3` (đã verify trên Etherscan).
- Transaction deploy `Vendor`: `0x9e1455313cb5977d3a4cca06c076248b017666b01dcc4be6031d81c3f3e4a67d` (đã verify trên Etherscan).
- Frontend Next.js cấu hình `targetNetworks: [chains.sepolia]` và đã deploy production trên Vercel.
