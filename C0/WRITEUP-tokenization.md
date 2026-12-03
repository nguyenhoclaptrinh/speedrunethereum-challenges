# Writeup: Challenge Tokenization - SpeedRunEthereum

## 1. Thông tin chung

- Challenge: Tokenization, NFT ERC-721 trên SpeedRunEthereum
- Framework: Hardhat, Scaffold-ETH 2 (create-eth 2.0.23)
- Môi trường: Linux, Node v24.18.0, Yarn 4.13.0, Git 2.53.0
- Contract: YourCollectible (symbol YCB), ERC-721 Enumerable + URIStorage
- Frontend: Next.js App Router, metadata NFT lưu trên IPFS

## 2. Kết quả nộp bài

- URL đã triển khai: https://tokenization-kohl.vercel.app
- URL hợp đồng testnet: https://sepolia.etherscan.io/address/0xce3d7ee187685ff7811dea8288ded5941565860f

## 3. Tổng quan giải pháp

`YourCollectible.sol` là ERC-721 đầy đủ (Enumerable + URIStorage). `mintItem(to, uri)` tăng `tokenIdCounter` rồi mint, không có access control, đúng thiết kế của challenge.

Mỗi NFT lưu `tokenURI` trỏ metadata IPFS. Frontend lấy 6 metadata mẫu (Buffalo, Zebra, Rhino, ...) theo `tokenIdCounter % 6`, upload qua route `/api/ipfs/add` rồi gọi `mintItem`.

Transfer dùng `transferFrom` sau khi `approve` hoặc `setApprovalForAll`. Mọi thay đổi chủ phát event `Transfer`, trang `/transfers` đọc lại bằng `useScaffoldEventHistory`.

## 4. Quá trình làm theo checkpoint

### Checkpoint 0: Environment

Tạo project bằng `npx create-eth@2.0.23 -e challenge-tokenization challenge-tokenization`, chọn Hardhat. Chạy `yarn chain`, `yarn deploy`, `yarn start` rồi mở `http://localhost:3000`.

### Checkpoint 1: Gas và ví

Local dùng burner wallet, ví tạo sẵn và tự ký giao dịch. Ngắt MetaMask, mở cửa sổ ẩn danh để lấy địa chỉ burner, rồi dùng faucet ở cửa sổ chính gửi ETH test cho địa chỉ đó.

### Checkpoint 2: Minting

Mint NFT ở tab My NFTs; NFT hiện trong danh sách kèm metadata IPFS. Sau đó transfer 1 token sang địa chỉ ví thứ hai và mint thêm từ ví đó.

Kiểm tra chủ sở hữu bằng `ownerOf(tokenId)` ở tab Debug Contracts sau mint và sau transfer. Chỉ owner hoặc địa chỉ được approve mới transfer được; transfer đổi chủ nguyên tử và phát event `Transfer`. `balanceOf` đếm số token một địa chỉ giữ, `tokenOfOwnerByIndex` duyệt token theo chỉ số.

Kết quả `yarn test`:

```
  🚩 Challenge: 🎟 Tokenization 🤓
    YourCollectible
	  🛰  Contract deployed on 0x5FbDB2315678afecb367f032d93F642f64180aa3
      ✔ Should deploy the contract
      mintItem()
	  🧑‍🏫 Tester Address:  0xf39Fd6e51aad88F6F4ce6aB8827279cffFb92266
	  ⚖️ Starting balance:  0
	  🔨 Minting...
	  🏷  mint tx:  0xb70f26de4fb496789914f8b267935922bebd3231f870db37b84548e2ab09a4c9
	  ⏳ Waiting for confirmation...
	  🔎 Checking new balance:  0
        ✔ Should be able to mint an NFT
        ✔ Should track tokens of owner by index

  3 passing (564ms)
```

### Checkpoint 3: Deploy contract lên Sepolia

Tạo deployer bằng `yarn generate` (password mã hóa private key), kiểm tra bằng `yarn account`, nạp Sepolia ETH từ faucet rồi deploy bằng `yarn deploy --network sepolia`.

Contract `0xce3d7ee187685ff7811dea8288ded5941565860f`, tx deploy `0xe2e818d7a32088b42e30a72c188500cd0dab03dcd9768a2a1719b4765b0b4ea3`.

### Checkpoint 4: Ship frontend

Sửa `packages/nextjs/scaffold.config.ts`: `targetNetworks: [chains.sepolia]` và `burnerWalletMode: "allNetworks"`. Deploy bằng `yarn vercel:login`, `yarn vercel`, rồi `yarn vercel --prod`.

Kết quả: https://tokenization-kohl.vercel.app

### Checkpoint 5: Verify contract

`yarn verify --network sepolia` xác nhận contract đã verify; source đọc được trên Sepolia Etherscan ở mục 2.

## 5. Kiểm chứng

`yarn test` pass 3/3, output ở Checkpoint 2. Bundle frontend trên Vercel trỏ `chains.sepolia` và đúng địa chỉ contract `0xce3d7ee187685ff7811dea8288ded5941565860f`.
