# Writeup: Challenge 5 - Oracles (SpeedRunEthereum)

## 1. Thông tin chung

- Challenge: `challenge-oracles` (`create-eth@2.0.23`, Hardhat + Next.js App Router)
- Môi trường: WSL Ubuntu (Node `v22.22.1`, Yarn `4.13.0`, `hardhat-deploy@2.0.30`, `solc 0.8.30`)
- Hợp đồng:
  - `00_Whitelist`: `WhitelistOracle.sol`, `SimpleOracle.sol`, `StatisticsUtils.sol`
  - `01_Staking`: `StakingOracle.sol`, `OracleToken.sol` (`ORA`)
  - `02_Optimistic`: `OptimisticOracle.sol`, `Decider.sol`

## 2. Kết quả triển khai

- Frontend Vercel: https://challenge-oracles-omega.vercel.app
- Testnet contract URL (`WhitelistOracle`): https://sepolia.etherscan.io/address/0xfc1d4d21d6b6d4846c51e19de48c54363479897e
- Testnet contract URL (`ORA`): https://sepolia.etherscan.io/address/0xa4bd907d8f9dc8c0ccf1e8470bafd7f25e9921cf
- Testnet contract URL (`StakingOracle`): https://sepolia.etherscan.io/address/0xab1729ac098d64c52714dcaf3d5d209fe62486b4
- Testnet contract URL (`OptimisticOracle`): https://sepolia.etherscan.io/address/0x4e57fe4b674bfabfdfa1440397b1b8e180643e1e
- Testnet contract URL (`Decider`): https://sepolia.etherscan.io/address/0xe42acea56bd66c6edd1716339a54f53c1834fc64

## 3. Phân tích ba kiến trúc Oracle

### 3.1. Whitelist Oracle (`00_Whitelist`)

Mô hình tin cậy dựa trên danh sách các `SimpleOracle` do `owner` quản lý:
- `addOracle(address _owner)` triển khai trực tiếp một hợp đồng `SimpleOracle(_owner)` mới và đẩy vào mảng `oracles`.
- `removeOracle(uint256 index)` sử dụng mẫu **swap-and-pop** (`O(1)`) và revert `IndexOutOfBounds()` nếu chỉ số vượt quá độ dài mảng.
- `getPrice()` và `getActiveOracleNodes()` chỉ giữ lại các oracle có `timestamp > 0 && block.timestamp - timestamp <= STALE_DATA_WINDOW` (`24 seconds`), loại bỏ dữ liệu cũ trước khi sắp xếp bằng `StatisticsUtils.sort()` và lấy trung vị `getMedian()`.

### 3.2. Staking Oracle (`01_Staking`)

Mô hình bảo chứng kinh tế dùng token `ORA` (`StakingOracle` là `owner` của `ORA` để có quyền `mint` thưởng):
- **Đăng ký và ký quỹ:** `registerNode(amount)` yêu cầu tối thiểu `MINIMUM_STAKE = 100 ether` ORA, lưu `firstBucket = getCurrentBucketNumber()` (`(block.number / 24) + 1`).
- **Báo cáo theo bucket và phạt không hoạt động:** Mỗi node chỉ báo cáo tối đa 1 lần trong mỗi bucket 24 block (`AlreadyReportedInCurrentBucket()`). `getEffectiveStake()` khấu trừ `INACTIVITY_PENALTY = 1 ether` cho mỗi bucket bị bỏ lỡ (`expectedReports = currentBucket - firstBucket`), sàn về `0`. Nếu `effectiveStake < MINIMUM_STAKE`, `reportPrice()` bị từ chối với `InsufficientStake()`.
- **Chốt trung vị và cắt phạt (`slashNode`):** Chỉ cho phép với các bucket quá khứ (`OnlyPastBucketsAllowed()`). Nếu độ lệch tuyệt đối so với `medianPrice` vượt quá `MAX_DEVIATION_BPS = 1000` (tức `> 10%` chặt, đúng 10% không bị phạt), `slashNode()` trừ `MISREPORT_PENALTY = 100 ether` ORA, thưởng `10%` cho người tố cáo (`SLASHER_REWARD_PERCENTAGE = 10`), đánh dấu `slashedOffenses` và xóa node khỏi `nodeAddresses` nếu `remainingStake == 0`.
- **Rút khỏi hệ thống (`exitNode`):** Bắt buộc chờ tối thiểu `WAITING_PERIOD = 2` bucket sau lần báo cáo cuối (`WaitingPeriodNotOver()`) và chỉ hoàn trả `getEffectiveStake(msg.sender)` (đã trừ phạt bất hoạt).

### 3.3. Optimistic Oracle (`02_Optimistic`)

Mô hình lạc quan giả định đề xuất là đúng nếu không bị phản đối trong cửa sổ tranh chấp (`DISPUTE_WINDOW = 3 minutes`):
- **Tạo yêu cầu (`assertEvent`):** Asserter gửi `msg.value > 0` làm `reward`; hợp đồng tự ấn định `bond = 2 * reward`, kiểm tra `startTime >= block.timestamp` và `endTime >= startTime + MINIMUM_ASSERTION_WINDOW` (`3 minutes`).
- **Đề xuất và tranh chấp:** `proposeOutcome` chỉ chạy trong `[startTime, endTime]`, yêu cầu đúng `bond` và gia hạn `endTime = block.timestamp + DISPUTE_WINDOW`. Trong khoảng thời gian này, `disputeOutcome` cho phép disputer đặt đối ứng `bond`.
- **Tất toán:** Không có tranh chấp sau `endTime` -> `claimUndisputedReward` trả `reward + bond` (`3 * reward`) cho proposer; hết hạn không ai đề xuất -> `claimRefund` hoàn `reward` cho asserter; có tranh chấp -> `Decider.settleDispute()` gọi `settleAssertion()` xác định `winner`, sau đó `claimDisputedReward` trả `3 * reward` cho người thắng.

## 4. Số liệu thực nghiệm (Unit Tests & Gas)

Tổng hợp `yarn test` đạt **81/81** ca kiểm thử (14 ca `WhitelistOracle`, 32 ca `StakingOracle`, 35 ca `OptimisticOracle`):

| Hợp đồng | Hàm tiêu biểu | Avg Gas | Deployment Gas | Bytecode Size |
| :--- | :--- | ---: | ---: | ---: |
| `WhitelistOracle` | `addOracle` / `getPrice` | 184,796 / 52,235 | 788,790 | 3,299 bytes |
| `StakingOracle` | `registerNode` / `reportPrice` / `slashNode` | 153,216 / 141,856 / 110,789 | 1,489,796 | 6,530 bytes |
| `OptimisticOracle` | `assertEvent` / `proposeOutcome` / `claimUndisputedReward` | 211,892 / 79,291 / 68,666 | 1,608,529 | 6,874 bytes |

## 5. Kiểm chứng triển khai Sepolia

- `WhitelistOracle`: `0xfc1d4d21d6b6d4846c51e19de48c54363479897e` (tx `0x36a5e5104cc355345dba51725fb7893b69604560b8b210a2acc038fc559c4f90`)
- `ORA`: `0xa4bd907d8f9dc8c0ccf1e8470bafd7f25e9921cf` (tx `0x3a692516f06210342afa82206b456811bf834ae200e42ef4ffed9bf420bf87af`)
- `StakingOracle`: `0xab1729ac098d64c52714dcaf3d5d209fe62486b4` (tx `0x1999050bf571da623d7c9dd787c954260749ff01f552743a2039a072601c3a13`)
- `OptimisticOracle`: `0x4e57fe4b674bfabfdfa1440397b1b8e180643e1e` (tx `0xc010b29dcf6797f170e6afa9f1129177793270e53c566bfa1d67f88ca3f41fbc`)
- `Decider`: `0xe42acea56bd66c6edd1716339a54f53c1834fc64` (tx `0x7ec894563fae516aa36f573539b5ea940684e0ff7ed3e2ec896e0bd0993d4ebe`)
- Frontend Next.js cấu hình `targetNetworks: [chains.sepolia]` và đã deploy production trên Vercel.
