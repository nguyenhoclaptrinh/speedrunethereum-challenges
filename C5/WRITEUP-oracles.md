# Writeup: Challenge Oracles - SpeedRunEthereum

## 1. Thông tin chung

- Challenge: Oracles trên SpeedRunEthereum (`challenge-oracles`)
- Framework: Hardhat, Scaffold-ETH 2 (`create-eth@2.0.23`)
- Môi trường: WSL Ubuntu (Linux), Node v22.22.1, Yarn 4.13.0, Git 2.53.0
- Contract:
  - `00_Whitelist`: `WhitelistOracle`, `SimpleOracle`
  - `01_Staking`: `ORA` (`OracleToken`), `StakingOracle`
  - `02_Optimistic`: `OptimisticOracle`, `Decider`
- Frontend: Next.js App Router, các trang `/whitelist`, `/staking`, `/optimistic`

## 2. Kết quả nộp bài

- URL đã triển khai: https://challenge-oracles-omega.vercel.app
- Hợp đồng trên Sepolia:
  - `WhitelistOracle`: https://sepolia.etherscan.io/address/0xfc1d4d21d6b6d4846c51e19de48c54363479897e
  - `ORA`: https://sepolia.etherscan.io/address/0xa4bd907d8f9dc8c0ccf1e8470bafd7f25e9921cf
  - `StakingOracle`: https://sepolia.etherscan.io/address/0xab1729ac098d64c52714dcaf3d5d209fe62486b4
  - `OptimisticOracle`: https://sepolia.etherscan.io/address/0x4e57fe4b674bfabfdfa1440397b1b8e180643e1e
  - `Decider`: https://sepolia.etherscan.io/address/0xe42acea56bd66c6edd1716339a54f53c1834fc64

## 3. Tổng quan giải pháp

Challenge triển khai 3 mô hình oracle theo mức độ phi tập trung tăng dần:

1. **Whitelist Oracle:** Owner thêm/xóa các `SimpleOracle`; `getPrice()` lọc dữ liệu còn hạn trong `STALE_DATA_WINDOW = 24 seconds`, sắp xếp và trả trung vị qua `StatisticsUtils`.
2. **Staking Oracle:** Các node stake tối thiểu `100 ORA`, báo cáo giá theo từng bucket 24 block, nhận thưởng `1 ORA/report`, bị phạt không hoạt động (`1 ORA/bucket` bỏ lỡ) khi rút (`exitNode` trả `getEffectiveStake`) và bị slash `100 ORA` (10% cho slasher) nếu báo giá lệch quá `10%` (`MAX_DEVIATION_BPS = 1000`) so với median bucket.
3. **Optimistic Oracle:** Người tạo assertion gửi ETH `reward`; proposer đặt cọc `bond = 2 * reward`; trong `DISPUTE_WINDOW = 3 minutes`, nếu không có tranh chấp proposer nhận `reward + bond`, nếu có disputer đặt đối ứng `bond`, `Decider` phân xử qua `settleAssertion()` để người thắng nhận `reward + bond`.

## 4. Quá trình làm theo checkpoint

### Checkpoint 0: Environment

Khởi tạo project bằng `npx create-eth@2.0.23 -e challenge-oracles challenge-oracles -s hardhat`. Ghim `hardhat-deploy@2.0.30` để tương thích `rocketh@0.19.20`.

### Checkpoint 1: Whitelist Oracle

Cài đặt `addOracle`, `removeOracle` (swap-and-pop), `getPrice` và `getActiveOracleNodes` trong `WhitelistOracle.sol` (`14 passing`).

### Checkpoint 2: Staking Oracle

Cài đặt `registerNode`, `reportPrice`, `claimReward`, `addStake`, `recordBucketMedian`, `slashNode`, `exitNode` cùng các hàm view (`getLatestPrice`, `getPastPrice`, `getSlashedStatus`, `getEffectiveStake`, `getOutlierNodes`) trong `StakingOracle.sol` (`32 passing`).

### Checkpoint 3–6: Optimistic Oracle

Cài đặt vòng đời assertion (`assertEvent`, `proposeOutcome`, `disputeOutcome`), nhận thưởng/hoàn tiền (`claimUndisputedReward`, `claimDisputedReward`, `claimRefund`), phân xử (`settleAssertion`) và truy vấn trạng thái/kết quả (`getState`, `getResolution`) trong `OptimisticOracle.sol` (`35 passing`).

Kết quả `yarn test`:

```
  81 passing (6s)
```

### Deploy, Verify và Ship Frontend

- Deploy Sepolia:
  - `WhitelistOracle`: `0xfc1d4d21d6b6d4846c51e19de48c54363479897e` (tx `0x36a5e5104cc355345dba51725fb7893b69604560b8b210a2acc038fc559c4f90`)
  - `ORA`: `0xa4bd907d8f9dc8c0ccf1e8470bafd7f25e9921cf` (tx `0x3a692516f06210342afa82206b456811bf834ae200e42ef4ffed9bf420bf87af`)
  - `StakingOracle`: `0xab1729ac098d64c52714dcaf3d5d209fe62486b4` (tx `0x1999050bf571da623d7c9dd787c954260749ff01f552743a2039a072601c3a13`)
  - `OptimisticOracle`: `0x4e57fe4b674bfabfdfa1440397b1b8e180643e1e` (tx `0xc010b29dcf6797f170e6afa9f1129177793270e53c566bfa1d67f88ca3f41fbc`)
  - `Decider`: `0xe42acea56bd66c6edd1716339a54f53c1834fc64` (tx `0x7ec894563fae516aa36f573539b5ea940684e0ff7ed3e2ec896e0bd0993d4ebe`)
- `packages/nextjs/scaffold.config.ts` trỏ `targetNetworks: [chains.sepolia]`, `burnerWalletMode: "allNetworks"`; bổ sung `"resolutions": { "@coinbase/cdp-sdk": "1.52.0" }` vào `packages/nextjs/package.json` và ship Vercel tại https://challenge-oracles-omega.vercel.app.

## 5. Kiểm chứng

`yarn test` pass 81/81 trên cả 3 mô hình oracle; tất cả contract đã deploy lên Sepolia; frontend production trên Vercel build thành công và trỏ đúng `chains.sepolia`.
