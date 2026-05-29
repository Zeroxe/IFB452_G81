// SPDX-License-Identifier: MIT
pragma solidity ^0.8.19;

interface IStakeholderAuthorization {
    function isInspector(address) external view returns (bool);
}

interface IVehicleRegistry {
    function isVehicleRegistered(string memory vin) external view returns (bool);
}

// Records roadworthy inspection results. Only whitelisted inspectors can write here.
// Fraud detection: if a vehicle gets 2+ FAILs within 7 days and then a PASS,
// the PASS is automatically flagged as suspicious.
// getLatestPassedInspection() is called by VehicleRegistry to validate ownership transfers.

contract RoadworthyInspection {

    IStakeholderAuthorization public authContract;
    IVehicleRegistry          public vehicleRegistry;

    uint256 private constant SUSPICIOUS_WINDOW = 7 days;
    uint256 private constant FAILURE_THRESHOLD = 2;

    struct InspectionRecord {
        address inspector;
        bool    passed;
        string  failureReasons;
        uint256 timestamp;
        bool    flaggedSuspicious; // true if this PASS followed 2+ recent FAILs
    }

    mapping(string => InspectionRecord[]) private inspectionRecords;
    mapping(string => bool)               private suspiciousVehicles;

    event InspectionLogged(string indexed vin, bool passed, address indexed inspector, uint256 timestamp);
    event SuspiciousPatternFlagged(string indexed vin, uint256 timestamp);

    constructor(address _authContract, address _vehicleRegistry) {
        authContract    = IStakeholderAuthorization(_authContract);
        vehicleRegistry = IVehicleRegistry(_vehicleRegistry);
    }

    function logInspection(string memory vin, bool passed, string memory failureReasons) public {
        require(authContract.isInspector(msg.sender), "Only whitelisted inspectors can log inspections");
        require(vehicleRegistry.isVehicleRegistered(vin), "Vehicle not found");

        // Only a PASS can be suspicious — check if it follows recent failures.
        bool isSuspicious = passed && _hasSuspiciousPattern(vin);

        inspectionRecords[vin].push(InspectionRecord({
            inspector:         msg.sender,
            passed:            passed,
            failureReasons:    failureReasons,
            timestamp:         block.timestamp,
            flaggedSuspicious: isSuspicious
        }));

        emit InspectionLogged(vin, passed, msg.sender, block.timestamp);

        if (isSuspicious) {
            suspiciousVehicles[vin] = true;
            emit SuspiciousPatternFlagged(vin, block.timestamp);
        }
    }

    // Anyone can manually trigger the suspicious check — logInspection handles it automatically.
    function flagSuspiciousPattern(string memory vin) public {
        require(vehicleRegistry.isVehicleRegistered(vin), "Vehicle not found");
        require(_hasSuspiciousPattern(vin), "No suspicious pattern detected for this vehicle");
        suspiciousVehicles[vin] = true;
        emit SuspiciousPatternFlagged(vin, block.timestamp);
    }

    // Returns true if there are 2+ FAIL results within the last 7 days.
    function _hasSuspiciousPattern(string memory vin) internal view returns (bool) {
        InspectionRecord[] storage records = inspectionRecords[vin];
        uint256 recentFailures = 0;
        for (uint256 i = 0; i < records.length; i++) {
            if (!records[i].passed && (block.timestamp - records[i].timestamp) <= SUSPICIOUS_WINDOW) {
                recentFailures++;
            }
        }
        return recentFailures >= FAILURE_THRESHOLD;
    }

    function getInspectionHistory(string memory vin) public view returns (InspectionRecord[] memory) {
        return inspectionRecords[vin];
    }

    function getLatestInspection(string memory vin) public view returns (
        address inspector, bool passed, string memory failureReasons,
        uint256 timestamp, bool flaggedSuspicious
    ) {
        require(inspectionRecords[vin].length > 0, "No inspection records found for this vehicle");
        InspectionRecord memory r = inspectionRecords[vin][inspectionRecords[vin].length - 1];
        return (r.inspector, r.passed, r.failureReasons, r.timestamp, r.flaggedSuspicious);
    }

    // Iterates backwards to find the most recent PASS. Returns 0 if none found.
    // VehicleRegistry uses this to block transfers when no valid cert exists.
    function getLatestPassedInspection(string memory vin) public view returns (uint256) {
        InspectionRecord[] storage records = inspectionRecords[vin];
        for (uint256 i = records.length; i > 0; i--) {
            if (records[i - 1].passed) return records[i - 1].timestamp;
        }
        return 0;
    }

    function isFlaggedSuspicious(string memory vin) public view returns (bool) {
        return suspiciousVehicles[vin];
    }
}
