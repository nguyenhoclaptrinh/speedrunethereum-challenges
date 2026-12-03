// SPDX-License-Identifier: MIT
pragma solidity >=0.8.0 <0.9.0;

import { ORA } from "./OracleToken.sol";
import { StatisticsUtils } from "../utils/StatisticsUtils.sol";

contract StakingOracle {
    using StatisticsUtils for uint256[];

    /////////////////
    /// Errors //////
    /////////////////

    error NodeNotRegistered();
    error InsufficientStake();
    error NodeAlreadyRegistered();
    error NoRewardsAvailable();
    error OnlyPastBucketsAllowed();
    error NodeAlreadySlashed();
    error AlreadyReportedInCurrentBucket();
    error NotDeviated();
    error WaitingPeriodNotOver();
    error InvalidPrice();
    error IndexOutOfBounds();
    error NodeNotAtGivenIndex();
    error TransferFailed();
    error MedianNotRecorded();
    error BucketMedianAlreadyRecorded();
    error NodeDidNotReport();

    //////////////////////
    /// State Variables //
    //////////////////////

    ORA public oracleToken;

    struct OracleNode {
        uint256 stakedAmount;
        uint256 lastReportedBucket;
        uint256 reportCount;
        uint256 claimedReportCount;
        uint256 firstBucket;
        bool active;
    }

    struct BlockBucket {
        mapping(address => bool) slashedOffenses;
        address[] reporters;
        uint256[] prices;
        uint256 medianPrice;
    }

    mapping(address => OracleNode) public nodes;
    mapping(uint256 => BlockBucket) public blockBuckets;
    address[] public nodeAddresses;

    uint256 public constant MINIMUM_STAKE = 100 ether;
    uint256 public constant BUCKET_WINDOW = 24;
    uint256 public constant SLASHER_REWARD_PERCENTAGE = 10;
    uint256 public constant REWARD_PER_REPORT = 1 ether;
    uint256 public constant INACTIVITY_PENALTY = 1 ether;
    uint256 public constant MISREPORT_PENALTY = 100 ether;
    uint256 public constant MAX_DEVIATION_BPS = 1000;
    uint256 public constant WAITING_PERIOD = 2;

    ////////////////
    /// Events /////
    ////////////////

    event NodeRegistered(address indexed node, uint256 stakedAmount);
    event PriceReported(address indexed node, uint256 price, uint256 bucketNumber);
    event BucketMedianRecorded(uint256 indexed bucketNumber, uint256 medianPrice);
    event NodeSlashed(address indexed node, uint256 amount);
    event NodeRewarded(address indexed node, uint256 amount);
    event StakeAdded(address indexed node, uint256 amount);
    event NodeExited(address indexed node, uint256 amount);

    ///////////////////
    /// Modifiers /////
    ///////////////////

    modifier onlyNode() {
        if (nodes[msg.sender].active == false) revert NodeNotRegistered();
        _;
    }

    ///////////////////
    /// Constructor ///
    ///////////////////

    constructor(address oraTokenAddress) {
        oracleToken = ORA(payable(oraTokenAddress));
    }

    ///////////////////
    /// Functions /////
    ///////////////////

    function registerNode(uint256 amount) public {
        if (nodes[msg.sender].active) revert NodeAlreadyRegistered();
        if (amount < MINIMUM_STAKE) revert InsufficientStake();

        bool success = oracleToken.transferFrom(msg.sender, address(this), amount);
        if (!success) revert TransferFailed();

        nodes[msg.sender] = OracleNode({
            stakedAmount: amount,
            lastReportedBucket: 0,
            reportCount: 0,
            claimedReportCount: 0,
            firstBucket: getCurrentBucketNumber(),
            active: true
        });
        nodeAddresses.push(msg.sender);

        emit NodeRegistered(msg.sender, amount);
    }

    function reportPrice(uint256 price) public onlyNode {
        if (price == 0) revert InvalidPrice();
        if (getEffectiveStake(msg.sender) < MINIMUM_STAKE) revert InsufficientStake();

        uint256 currentBucket = getCurrentBucketNumber();
        OracleNode storage node = nodes[msg.sender];
        if (node.lastReportedBucket == currentBucket) revert AlreadyReportedInCurrentBucket();

        node.lastReportedBucket = currentBucket;
        node.reportCount++;

        BlockBucket storage bucket = blockBuckets[currentBucket];
        bucket.reporters.push(msg.sender);
        bucket.prices.push(price);

        emit PriceReported(msg.sender, price, currentBucket);
    }

    function claimReward() public {
        OracleNode storage node = nodes[msg.sender];
        uint256 unclaimed = node.reportCount - node.claimedReportCount;
        if (unclaimed == 0) revert NoRewardsAvailable();

        node.claimedReportCount = node.reportCount;
        uint256 reward = unclaimed * REWARD_PER_REPORT;
        oracleToken.mint(msg.sender, reward);

        emit NodeRewarded(msg.sender, reward);
    }

    function addStake(uint256 amount) public onlyNode {
        if (amount == 0) revert InsufficientStake();

        bool success = oracleToken.transferFrom(msg.sender, address(this), amount);
        if (!success) revert TransferFailed();

        nodes[msg.sender].stakedAmount += amount;
        emit StakeAdded(msg.sender, amount);
    }

    function recordBucketMedian(uint256 bucketNumber) public {
        if (bucketNumber >= getCurrentBucketNumber()) revert OnlyPastBucketsAllowed();

        BlockBucket storage bucket = blockBuckets[bucketNumber];
        if (bucket.medianPrice != 0) revert BucketMedianAlreadyRecorded();

        uint256[] memory prices = bucket.prices;
        prices.sort();
        uint256 median = prices.getMedian();
        bucket.medianPrice = median;

        emit BucketMedianRecorded(bucketNumber, median);
    }

    function slashNode(
        address nodeToSlash,
        uint256 bucketNumber,
        uint256 reportIndex,
        uint256 nodeAddressesIndex
    ) public {
        if (bucketNumber >= getCurrentBucketNumber()) revert OnlyPastBucketsAllowed();

        BlockBucket storage bucket = blockBuckets[bucketNumber];
        if (bucket.medianPrice == 0) revert MedianNotRecorded();
        if (bucket.slashedOffenses[nodeToSlash]) revert NodeAlreadySlashed();
        if (reportIndex >= bucket.reporters.length) revert IndexOutOfBounds();
        if (bucket.reporters[reportIndex] != nodeToSlash) revert NodeNotAtGivenIndex();

        uint256 reportedPrice = bucket.prices[reportIndex];
        if (!_checkPriceDeviated(reportedPrice, bucket.medianPrice)) revert NotDeviated();

        bucket.slashedOffenses[nodeToSlash] = true;

        OracleNode storage node = nodes[nodeToSlash];
        uint256 penalty = node.stakedAmount >= MISREPORT_PENALTY ? MISREPORT_PENALTY : node.stakedAmount;
        node.stakedAmount -= penalty;

        uint256 slasherReward = (penalty * SLASHER_REWARD_PERCENTAGE) / 100;
        uint256 burnAmount = penalty - slasherReward;

        if (slasherReward > 0) {
            bool ok = oracleToken.transfer(msg.sender, slasherReward);
            if (!ok) revert TransferFailed();
        }
        if (burnAmount > 0) {
            oracleToken.burn(burnAmount);
        }

        if (node.stakedAmount == 0 && node.active) {
            _removeNode(nodeToSlash, nodeAddressesIndex);
        }

        emit NodeSlashed(nodeToSlash, penalty);
    }

    function exitNode(uint256 index) public onlyNode {
        OracleNode memory node = nodes[msg.sender];
        if (getCurrentBucketNumber() < node.lastReportedBucket + WAITING_PERIOD) {
            revert WaitingPeriodNotOver();
        }

        uint256 stakeToReturn = getEffectiveStake(msg.sender);
        _removeNode(msg.sender, index);

        if (stakeToReturn > 0) {
            bool ok = oracleToken.transfer(msg.sender, stakeToReturn);
            if (!ok) revert TransferFailed();
        }

        emit NodeExited(msg.sender, stakeToReturn);
    }

    ////////////////////////
    /// View Functions /////
    ////////////////////////

    function getCurrentBucketNumber() public view returns (uint256) {
        return (block.number / BUCKET_WINDOW) + 1;
    }

    function getNodeAddresses() public view returns (address[] memory) {
        return nodeAddresses;
    }

    function getLatestPrice() public view returns (uint256) {
        uint256 currentBucket = getCurrentBucketNumber();
        if (currentBucket <= 1) revert MedianNotRecorded();
        uint256 median = blockBuckets[currentBucket - 1].medianPrice;
        if (median == 0) revert MedianNotRecorded();
        return median;
    }

    function getPastPrice(uint256 bucketNumber) public view returns (uint256) {
        uint256 median = blockBuckets[bucketNumber].medianPrice;
        if (median == 0) revert MedianNotRecorded();
        return median;
    }

    function getSlashedStatus(
        address nodeAddress,
        uint256 bucketNumber
    ) public view returns (uint256 price, bool slashed) {
        BlockBucket storage bucket = blockBuckets[bucketNumber];
        slashed = bucket.slashedOffenses[nodeAddress];
        uint256 len = bucket.reporters.length;
        for (uint256 i = 0; i < len; i++) {
            if (bucket.reporters[i] == nodeAddress) {
                price = bucket.prices[i];
                break;
            }
        }
    }

    function getEffectiveStake(address nodeAddress) public view returns (uint256) {
        OracleNode memory node = nodes[nodeAddress];
        if (!node.active) return 0;

        uint256 currentBucket = getCurrentBucketNumber();
        uint256 expectedReports = currentBucket > node.firstBucket ? currentBucket - node.firstBucket : 0;
        uint256 missedReports = expectedReports > node.reportCount ? expectedReports - node.reportCount : 0;
        uint256 penalty = missedReports * INACTIVITY_PENALTY;
        if (penalty >= node.stakedAmount) return 0;
        return node.stakedAmount - penalty;
    }

    function getOutlierNodes(uint256 bucketNumber) public view returns (address[] memory) {
        BlockBucket storage bucket = blockBuckets[bucketNumber];
        if (bucket.medianPrice == 0) revert MedianNotRecorded();

        uint256 len = bucket.reporters.length;
        address[] memory temp = new address[](len);
        uint256 count = 0;
        for (uint256 i = 0; i < len; i++) {
            if (_checkPriceDeviated(bucket.prices[i], bucket.medianPrice)) {
                temp[count] = bucket.reporters[i];
                count++;
            }
        }

        address[] memory outliers = new address[](count);
        for (uint256 i = 0; i < count; i++) {
            outliers[i] = temp[i];
        }
        return outliers;
    }

    //////////////////////////
    /// Internal Functions ///
    //////////////////////////

    function _removeNode(address nodeAddress, uint256 index) internal {
        if (index >= nodeAddresses.length) revert IndexOutOfBounds();
        if (nodeAddresses[index] != nodeAddress) revert NodeNotAtGivenIndex();

        nodeAddresses[index] = nodeAddresses[nodeAddresses.length - 1];
        nodeAddresses.pop();
        delete nodes[nodeAddress];
    }

    function _checkPriceDeviated(uint256 reportedPrice, uint256 medianPrice) internal pure returns (bool) {
        uint256 diff = reportedPrice > medianPrice ? reportedPrice - medianPrice : medianPrice - reportedPrice;
        return (diff * 10000) > (medianPrice * MAX_DEVIATION_BPS);
    }
}