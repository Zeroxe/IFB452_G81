// SPDX-License-Identifier: MIT
pragma solidity ^0.8.19;

interface IVehicleRegistry {
    function isVehicleRegistered(string memory vin) external view returns (bool);
}

// Records accidents and write-off determinations. Government Agency only.
// Written-off vehicles are linked to the PPSR and permanently blocked from ownership transfer.

contract IncidentReport {

    address public governmentAgency;
    IVehicleRegistry public vehicleRegistry;

    struct IncidentRecord {
        string  damageDescription;
        uint256 timestamp;
        address reportedBy;
    }

    struct WriteOffRecord {
        string  writeOffCategory; // "Statutory Write-Off" or "Repairable Write-Off"
        uint256 timestamp;
        bool    linkedToPPSR;
    }

    mapping(string => IncidentRecord[]) private incidentRecords;
    mapping(string => WriteOffRecord)   private writeOffRecords;
    mapping(string => bool)             private writtenOff;

    event AccidentReported(string indexed vin, string damageDescription, uint256 timestamp);
    event WriteOffRecorded(string indexed vin, string writeOffCategory, uint256 timestamp);

    modifier onlyGovernment() {
        require(msg.sender == governmentAgency, "Only Government Agency can perform this action");
        _;
    }

    constructor(address _vehicleRegistry) {
        governmentAgency = msg.sender;
        vehicleRegistry  = IVehicleRegistry(_vehicleRegistry);
    }

    function reportAccident(string memory vin, string memory damageDescription) public onlyGovernment {
        require(vehicleRegistry.isVehicleRegistered(vin), "Vehicle not found");
        require(bytes(damageDescription).length > 0, "Damage description is required");

        incidentRecords[vin].push(IncidentRecord({
            damageDescription: damageDescription,
            timestamp:         block.timestamp,
            reportedBy:        msg.sender
        }));

        emit AccidentReported(vin, damageDescription, block.timestamp);
    }

    // Once written off, the vehicle can never be transferred — writtenOff[vin] stays true forever.
    function recordWriteOff(string memory vin, string memory writeOffCategory) public onlyGovernment {
        require(vehicleRegistry.isVehicleRegistered(vin), "Vehicle not found");
        require(bytes(writeOffCategory).length > 0, "Write-off category is required");
        require(!writtenOff[vin], "Vehicle has already been written off");

        writeOffRecords[vin] = WriteOffRecord({
            writeOffCategory: writeOffCategory,
            timestamp:        block.timestamp,
            linkedToPPSR:     true
        });

        writtenOff[vin] = true;
        emit WriteOffRecorded(vin, writeOffCategory, block.timestamp);
    }

    function getIncidentHistory(string memory vin) public view returns (IncidentRecord[] memory) {
        return incidentRecords[vin];
    }

    function getWriteOffDetails(string memory vin) public view returns (
        string memory writeOffCategory, uint256 timestamp, bool linkedToPPSR
    ) {
        require(writtenOff[vin], "No write-off record found for this vehicle");
        WriteOffRecord memory r = writeOffRecords[vin];
        return (r.writeOffCategory, r.timestamp, r.linkedToPPSR);
    }

    // Called by VehicleRegistry.transferOwnership() to block written-off vehicles.
    function isWrittenOff(string memory vin) public view returns (bool) {
        return writtenOff[vin];
    }
}
