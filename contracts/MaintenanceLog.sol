// SPDX-License-Identifier: MIT
pragma solidity ^0.8.19;

interface IStakeholderAuthorization {
    function isMechanic(address) external view returns (bool);
}

interface IVehicleRegistry {
    function isVehicleRegistered(string memory vin) external view returns (bool);
}

// Records every service performed on a vehicle.
// Only whitelisted mechanics can write here.
// Odometer readings must always increase — rejects any reading lower than the last,
// preventing mileage rollback fraud.

contract MaintenanceLog {

    IStakeholderAuthorization public authContract;
    IVehicleRegistry          public vehicleRegistry;

    struct ServiceRecord {
        address mechanic;
        uint256 odometer;       // km at time of service
        string  serviceDetails;
        uint256 timestamp;
    }

    mapping(string => ServiceRecord[]) private serviceRecords;
    mapping(string => uint256)         private latestOdometer; // highest reading ever recorded per VIN

    event ServiceLogged(string indexed vin, uint256 odometer, address indexed mechanic, uint256 timestamp);

    constructor(address _authContract, address _vehicleRegistry) {
        authContract    = IStakeholderAuthorization(_authContract);
        vehicleRegistry = IVehicleRegistry(_vehicleRegistry);
    }

    function logService(string memory vin, uint256 odometer, string memory serviceDetails) public {
        require(authContract.isMechanic(msg.sender), "Only whitelisted mechanics can log service");
        require(vehicleRegistry.isVehicleRegistered(vin), "Vehicle not found");
        require(odometer >= latestOdometer[vin], "Odometer rollback detected");
        require(bytes(serviceDetails).length > 0, "Service details are required");

        serviceRecords[vin].push(ServiceRecord({
            mechanic:       msg.sender,
            odometer:       odometer,
            serviceDetails: serviceDetails,
            timestamp:      block.timestamp
        }));

        latestOdometer[vin] = odometer;

        emit ServiceLogged(vin, odometer, msg.sender, block.timestamp);
    }

    function getServiceHistory(string memory vin) public view returns (ServiceRecord[] memory) {
        return serviceRecords[vin];
    }

    function getLatestOdometer(string memory vin) public view returns (uint256) {
        return latestOdometer[vin];
    }
}
