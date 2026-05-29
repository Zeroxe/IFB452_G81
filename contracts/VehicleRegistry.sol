// SPDX-License-Identifier: MIT
pragma solidity ^0.8.19;

// Interfaces — only the functions this contract actually calls.
interface IStakeholderAuthorization {
    function isOEM(address) external view returns (bool);
}

// Set after deployment via setInspectionContract() to avoid a circular dependency
// (RoadworthyInspection needs VehicleRegistry's address, so neither can have the
// other's address at construction time).
interface IRoadworthyInspection {
    function getLatestPassedInspection(string memory vin) external view returns (uint256);
}

interface IIncidentReport {
    function isWrittenOff(string memory vin) external view returns (bool);
}

// Core contract — stores vehicle identity and ownership.
// OEMs register vehicles. Owners transfer them.
// Transfers require a valid roadworthy cert (< 12 months) and no write-off.

contract VehicleRegistry {

    address public governmentAgency;

    IStakeholderAuthorization public authContract;
    IRoadworthyInspection     public inspectionContract;
    IIncidentReport           public incidentContract;

    struct Vehicle {
        string  make;
        string  model;
        address currentOwner;
        address oem;
        uint256 registeredAt;
        bool    exists;       // used to distinguish a registered VIN from an empty mapping slot
    }

    mapping(string => Vehicle) private vehicles;

    uint256 private constant TWELVE_MONTHS = 365 days;

    event VehicleRegistered(string indexed vin, address indexed oem, uint256 timestamp);
    event OwnershipTransferred(string indexed vin, address indexed from, address indexed to, uint256 timestamp);

    modifier onlyGovernment() {
        require(msg.sender == governmentAgency, "Only Government Agency can perform this action");
        _;
    }

    constructor(address _authContract) {
        governmentAgency = msg.sender;
        authContract = IStakeholderAuthorization(_authContract);
    }

    // Called after deployment once RoadworthyInspection and IncidentReport are deployed.
    function setInspectionContract(address addr) public onlyGovernment {
        require(addr != address(0), "Invalid contract address");
        inspectionContract = IRoadworthyInspection(addr);
    }

    function setIncidentContract(address addr) public onlyGovernment {
        require(addr != address(0), "Invalid contract address");
        incidentContract = IIncidentReport(addr);
    }

    // Creates the first on-chain record for a vehicle. OEM starts as the initial owner.
    function registerVehicle(string memory vin, string memory make, string memory model) public {
        require(authContract.isOEM(msg.sender), "Only whitelisted OEMs can register vehicles");
        require(bytes(vin).length > 0, "VIN is required");
        require(bytes(make).length > 0, "Make is required");
        require(bytes(model).length > 0, "Model is required");
        require(!vehicles[vin].exists, "Duplicate VIN registration");

        vehicles[vin] = Vehicle({
            make:         make,
            model:        model,
            currentOwner: msg.sender,
            oem:          msg.sender,
            registeredAt: block.timestamp,
            exists:       true
        });

        emit VehicleRegistered(vin, msg.sender, block.timestamp);
    }

    // Transfers ownership. Blocked if the vehicle is written off or has no valid roadworthy cert.
    function transferOwnership(string memory vin, address newOwner) public {
        require(vehicles[vin].exists, "Vehicle not found");
        require(msg.sender == vehicles[vin].currentOwner, "Only the current owner can transfer ownership");
        require(newOwner != address(0), "Invalid new owner address");
        require(newOwner != msg.sender, "New owner must be a different address");
        require(!incidentContract.isWrittenOff(vin), "Written-off vehicles cannot be transferred");

        uint256 lastPass = inspectionContract.getLatestPassedInspection(vin);
        require(lastPass > 0, "No valid roadworthy certificate found");
        require(
            block.timestamp - lastPass <= TWELVE_MONTHS,
            "Roadworthy certificate has expired, must be less than 12 months old"
        );

        address previous = vehicles[vin].currentOwner;
        vehicles[vin].currentOwner = newOwner;

        emit OwnershipTransferred(vin, previous, newOwner, block.timestamp);
    }

    function getVehicleDetails(string memory vin) public view returns (
        string memory make,
        string memory model,
        address currentOwner,
        address oem,
        uint256 registeredAt
    ) {
        require(vehicles[vin].exists, "Vehicle not found");
        Vehicle memory v = vehicles[vin];
        return (v.make, v.model, v.currentOwner, v.oem, v.registeredAt);
    }

    // Called by MaintenanceLog and RoadworthyInspection before logging records.
    function isVehicleRegistered(string memory vin) public view returns (bool) {
        return vehicles[vin].exists;
    }
}
