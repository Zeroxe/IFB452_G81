// SPDX-License-Identifier: MIT
pragma solidity ^0.8.19;

// Controls who can write data to the DVHR system.
// The deploying wallet becomes the Government Agency and is the only one
// that can add or remove stakeholders (OEMs, Mechanics, Inspectors).

contract StakeholderAuthorization {

    address public governmentAgency;

    // The three roles that can interact with the system.
    // Stored as numbers internally: None=0, OEM=1, Mechanic=2, Inspector=3.
    enum Role { None, OEM, Mechanic, Inspector }

    struct Stakeholder {
        bool   isActive;    // false once revoked
        Role   role;
        string credential;  // ABN for mechanics, license number for inspectors
    }

    mapping(address => Stakeholder) private stakeholders;

    event StakeholderWhitelisted(address indexed stakeholder, Role role, uint256 timestamp);
    event AccessRevoked(address indexed stakeholder, uint256 timestamp);

    modifier onlyGovernment() {
        require(msg.sender == governmentAgency, "Only Government Agency can perform this action");
        _;
    }

    constructor() {
        governmentAgency = msg.sender;
    }

    // Shared logic for all three whitelist functions below.
    function _whitelist(address addr, Role role, string memory credential) internal {
        require(addr != address(0), "Invalid address");
        stakeholders[addr] = Stakeholder({ isActive: true, role: role, credential: credential });
        emit StakeholderWhitelisted(addr, role, block.timestamp);
    }

    function whitelistOEM(address addr) public onlyGovernment {
        _whitelist(addr, Role.OEM, "");
    }

    function whitelistMechanic(address addr, string memory abn) public onlyGovernment {
        require(bytes(abn).length > 0, "ABN required");
        _whitelist(addr, Role.Mechanic, abn);
    }

    function whitelistInspector(address addr, string memory licenseNumber) public onlyGovernment {
        require(bytes(licenseNumber).length > 0, "License number required");
        _whitelist(addr, Role.Inspector, licenseNumber);
    }

    // Sets isActive to false — the record stays on-chain but all role checks will fail.
    function revokeAccess(address addr) public onlyGovernment {
        require(stakeholders[addr].role != Role.None, "Stakeholder not found");
        require(stakeholders[addr].isActive, "Already revoked");
        stakeholders[addr].isActive = false;
        emit AccessRevoked(addr, block.timestamp);
    }

    // View functions — called by other contracts to check permissions before writes.

    function isWhitelisted(address addr) public view returns (bool) {
        return stakeholders[addr].isActive;
    }

    function isOEM(address addr) public view returns (bool) {
        return stakeholders[addr].isActive && stakeholders[addr].role == Role.OEM;
    }

    function isMechanic(address addr) public view returns (bool) {
        return stakeholders[addr].isActive && stakeholders[addr].role == Role.Mechanic;
    }

    function isInspector(address addr) public view returns (bool) {
        return stakeholders[addr].isActive && stakeholders[addr].role == Role.Inspector;
    }

    function getStakeholderRole(address addr) public view returns (string memory) {
        Role role = stakeholders[addr].role;
        if (role == Role.OEM)       return "OEM";
        if (role == Role.Mechanic)  return "Mechanic";
        if (role == Role.Inspector) return "Inspector";
        return "None";
    }

    function getCredential(address addr) public view returns (string memory) {
        require(stakeholders[addr].role != Role.None, "Stakeholder not found");
        return stakeholders[addr].credential;
    }
}
