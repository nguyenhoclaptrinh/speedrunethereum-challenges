//SPDX-License-Identifier: MIT
pragma solidity >=0.8.0 <0.9.0;

import "./SimpleOracle.sol";
import { StatisticsUtils } from "../utils/StatisticsUtils.sol";

contract WhitelistOracle {
    using StatisticsUtils for uint256[];

    /////////////////
    /// Errors //////
    /////////////////

    error OnlyOwner();
    error IndexOutOfBounds();
    error NoOraclesAvailable();

    //////////////////////
    /// State Variables //
    //////////////////////

    address public owner;
    SimpleOracle[] public oracles;
    uint256 public constant STALE_DATA_WINDOW = 24 seconds;

    ////////////////
    /// Events /////
    ////////////////

    event OracleAdded(address oracleAddress, address oracleOwner);
    event OracleRemoved(address oracleAddress);

    ///////////////////
    /// Modifiers /////
    ///////////////////

    modifier onlyOwner() {
        // if (msg.sender != owner) revert OnlyOwner();
        _;
    }

    ///////////////////
    /// Constructor ///
    ///////////////////

    constructor() {
        owner = msg.sender;
    }

    ///////////////////
    /// Functions /////
    ///////////////////

    function addOracle(address _owner) public onlyOwner {
        SimpleOracle newOracle = new SimpleOracle(_owner);
        oracles.push(newOracle);
        emit OracleAdded(address(newOracle), _owner);
    }

    function removeOracle(uint256 index) public onlyOwner {
        if (index >= oracles.length) revert IndexOutOfBounds();
        address removedAddress = address(oracles[index]);
        oracles[index] = oracles[oracles.length - 1];
        oracles.pop();
        emit OracleRemoved(removedAddress);
    }

    function getPrice() public view returns (uint256) {
        uint256 len = oracles.length;
        if (len == 0) revert NoOraclesAvailable();

        uint256[] memory temp = new uint256[](len);
        uint256 count = 0;
        for (uint256 i = 0; i < len; i++) {
            (uint256 p, uint256 ts) = oracles[i].getPrice();
            if (ts > 0 && block.timestamp - ts <= STALE_DATA_WINDOW) {
                temp[count] = p;
                count++;
            }
        }
        if (count == 0) revert NoOraclesAvailable();

        uint256[] memory activePrices = new uint256[](count);
        for (uint256 i = 0; i < count; i++) {
            activePrices[i] = temp[i];
        }
        activePrices.sort();
        return activePrices.getMedian();
    }

    function getActiveOracleNodes() public view returns (address[] memory) {
        uint256 len = oracles.length;
        address[] memory temp = new address[](len);
        uint256 count = 0;
        for (uint256 i = 0; i < len; i++) {
            (, uint256 ts) = oracles[i].getPrice();
            if (ts > 0 && block.timestamp - ts <= STALE_DATA_WINDOW) {
                temp[count] = address(oracles[i]);
                count++;
            }
        }

        address[] memory activeNodes = new address[](count);
        for (uint256 i = 0; i < count; i++) {
            activeNodes[i] = temp[i];
        }
        return activeNodes;
    }
}
