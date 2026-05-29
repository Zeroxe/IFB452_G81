"use strict";

// Paste your deployed contract addresses here after deploying via Remix.
const ADDR = {
  auth:        "0x89f0b6264124f6c78251939537A08355bcB6Ab56",
  registry:    "0x29967298fb71fc11F83591623593FEb859b9c7f0",
  maintenance: "0x3A01610274531AB72C5Fe1dC8B0Fac08561c35a1",
  inspection:  "0x216Cd90c21f3420043653e391Ed6b65cF4FA0AB8",
  incident:    "0x274aF148f8B15efBb22Bd59Fe03b8043E28038c5",
};

// ABIs — only the functions this page calls.
// "view" functions are free reads----------
//  the rest trigger a MetaMask transaction.
const AUTH_ABI = [
  "function whitelistOEM(address)",
  "function whitelistMechanic(address, string)",
  "function whitelistInspector(address, string)",
  "function revokeAccess(address)",
];

const REGISTRY_ABI = [
  "function registerVehicle(string, string, string)",
  "function transferOwnership(string, address)",
  "function isVehicleRegistered(string) view returns (bool)",
  "function getVehicleDetails(string) view returns (string make, string model, address currentOwner, address oem, uint256 registeredAt)",
];

const MAINTENANCE_ABI = [
  "function logService(string, uint256, string)",
  "function getServiceHistory(string) view returns (tuple(address mechanic, uint256 odometer, string serviceDetails, uint256 timestamp)[])",
];

const INSPECTION_ABI = [
  "function logInspection(string, bool, string)",
  "function getInspectionHistory(string) view returns (tuple(address inspector, bool passed, string failureReasons, uint256 timestamp, bool flaggedSuspicious)[])",
  "function isFlaggedSuspicious(string) view returns (bool)",
];

const INCIDENT_ABI = [
  "function reportAccident(string, string)",
  "function recordWriteOff(string, string)",
  "function getIncidentHistory(string) view returns (tuple(string damageDescription, uint256 timestamp, address reportedBy)[])",
  "function isWrittenOff(string) view returns (bool)",
  "function getWriteOffDetails(string) view returns (string writeOffCategory, uint256 timestamp, bool linkedToPPSR)",
];

let signer, c = {};

// Connects MetaMask, checks we're on Sepolia, then creates contract instances.
async function connectWallet() {
  if (!window.ethereum) return show("Install MetaMask to use DVHR.");
  try {
    const provider = new ethers.providers.Web3Provider(window.ethereum);
    await provider.send("eth_requestAccounts", []);

    const { chainId } = await provider.getNetwork();
    if (chainId !== 11155111) {
      show("Wrong network — please switch MetaMask to Sepolia and click Connect Wallet again.");
      return;
    }

    signer = provider.getSigner();
    const addr = await signer.getAddress();
    document.getElementById("walletStatus").innerText =
      "Connected: " + addr.slice(0, 6) + "..." + addr.slice(-4);

    // Only create a contract instance if the address is valid.
    const ok = a => ethers.utils.isAddress(a);
    if (ok(ADDR.auth))        c.auth        = new ethers.Contract(ADDR.auth,        AUTH_ABI,        signer);
    if (ok(ADDR.registry))    c.registry    = new ethers.Contract(ADDR.registry,    REGISTRY_ABI,    signer);
    if (ok(ADDR.maintenance)) c.maintenance = new ethers.Contract(ADDR.maintenance,  MAINTENANCE_ABI, signer);
    if (ok(ADDR.inspection))  c.inspection  = new ethers.Contract(ADDR.inspection,  INSPECTION_ABI,  signer);
    if (ok(ADDR.incident))    c.incident    = new ethers.Contract(ADDR.incident,    INCIDENT_ABI,    signer);

    const ready = [ADDR.auth, ADDR.registry, ADDR.maintenance, ADDR.inspection, ADDR.incident].filter(ok).length;
    show("Wallet connected: " + addr + "\n" + ready + "/5 contracts loaded."
      + (ready < 5 ? "\n\nPaste the remaining addresses into ADDR in app.js." : ""));
  } catch (e) { show(e.message); }
}

async function registerVehicle() {
  if (!signer) return show("Connect wallet first.");
  const vin = val("vin"), make = val("make"), model = val("model");
  try {
    show("Submitting...");
    const tx = await c.registry.registerVehicle(vin, make, model);
    await tx.wait(); // waits for the transaction to be confirmed on-chain
    show("Vehicle registered!\nVIN: " + vin + "\nMake: " + make + "\nModel: " + model);
  } catch (e) { show(e.reason || e.message); }
}

async function authoriseStakeholder() {
  if (!signer) return show("Connect wallet first.");
  const addr = val("stakeholderAddress"), role = val("role"), cred = val("credential");
  try {
    show("Submitting...");
    let tx;
    if (role === "OEM")       tx = await c.auth.whitelistOEM(addr);
    if (role === "Mechanic")  tx = await c.auth.whitelistMechanic(addr, cred);
    if (role === "Inspector") tx = await c.auth.whitelistInspector(addr, cred);
    await tx.wait();
    show(role + " authorised!\nAddress: " + addr);
  } catch (e) { show(e.reason || e.message); }
}

// Shows/hides the credential input depending on the selected role.
function updateCredentialField() {
  const role = val("role");
  document.getElementById("credentialWrapper").style.display =
    (role === "Mechanic" || role === "Inspector") ? "block" : "none";
  document.getElementById("credential").placeholder =
    role === "Mechanic" ? "ABN" : "License Number";
}

async function logMaintenance() {
  if (!signer) return show("Connect wallet first.");
  const vin = val("serviceVin"), odo = parseInt(val("odometer")), details = val("serviceDetails");
  try {
    show("Submitting...");
    const tx = await c.maintenance.logService(vin, odo, details);
    await tx.wait();
    show("Service logged!\nVIN: " + vin + "\nOdometer: " + odo.toLocaleString() + " km");
  } catch (e) { show(e.reason || e.message); }
}

async function logInspection() {
  if (!signer) return show("Connect wallet first.");
  const vin = val("inspectionVin"), passed = val("inspectionResult") === "true";
  try {
    show("Submitting...");
    const tx = await c.inspection.logInspection(vin, passed, val("inspectionNotes"));
    await tx.wait();
    // Check if this PASS triggered a suspicious flag (free view call, no transaction needed).
    const flagged = passed && await c.inspection.isFlaggedSuspicious(vin);
    show("Inspection logged!\nVIN: " + vin + "\nResult: " + (passed ? "PASS" : "FAIL") +
      (flagged ? "\n\nALERT: Suspicious pattern flagged!" : ""));
  } catch (e) { show(e.reason || e.message); }
}

async function reportIncident() {
  if (!signer) return show("Connect wallet first.");
  const vin = val("incidentVin"), type = val("incidentType");
  try {
    show("Submitting...");
    const tx = type === "Accident"
      ? await c.incident.reportAccident(vin, val("incidentDetails"))
      : await c.incident.recordWriteOff(vin, val("writeOffCategory"));
    await tx.wait();
    show(type + " recorded!\nVIN: " + vin);
  } catch (e) { show(e.reason || e.message); }
}

// Shows/hides the write-off category dropdown.
function updateIncidentType() {
  document.getElementById("writeOffCategoryWrapper").style.display =
    val("incidentType") === "Write-Off" ? "block" : "none";
}

async function searchVehicle() {
  if (!signer) return show("Connect wallet first.");
  const vin = val("searchVin");
  try {
    show("Searching...");
    if (!await c.registry.isVehicleRegistered(vin)) return show("Vehicle not found: " + vin);

    // Fire all reads in parallel — much faster than awaiting each one in sequence.
    const [details, services, inspections, incidents, writtenOff, suspicious] = await Promise.all([
      c.registry.getVehicleDetails(vin),
      c.maintenance.getServiceHistory(vin),
      c.inspection.getInspectionHistory(vin),
      c.incident.getIncidentHistory(vin),
      c.incident.isWrittenOff(vin),
      c.inspection.isFlaggedSuspicious(vin),
    ]);

    let out = "VIN: " + vin
      + "\nMake: " + details.make + "  Model: " + details.model
      + "\nOwner: " + details.currentOwner
      + "\nWrite-Off: " + (writtenOff ? "YES" : "No")
      + "  Suspicious: " + (suspicious ? "YES" : "No");

    out += "\n\nMAINTENANCE (" + services.length + " records)";
    services.forEach((r, i) =>
      out += "\n" + (i+1) + ". " + ts(r.timestamp) + " — " + Number(r.odometer).toLocaleString() + " km — " + r.serviceDetails
    );

    out += "\n\nINSPECTIONS (" + inspections.length + " records)";
    inspections.forEach((r, i) =>
      out += "\n" + (i+1) + ". " + ts(r.timestamp) + " — " + (r.passed ? "PASS" : "FAIL")
        + (r.failureReasons ? " — " + r.failureReasons : "")
        + (r.flaggedSuspicious ? " [SUSPICIOUS]" : "")
    );

    out += "\n\nINCIDENTS (" + incidents.length + " records)";
    incidents.forEach((r, i) =>
      out += "\n" + (i+1) + ". " + ts(r.timestamp) + " — " + r.damageDescription
    );

    // Only fetch write-off details if we know the vehicle is written off (avoids a revert).
    if (writtenOff) {
      const wo = await c.incident.getWriteOffDetails(vin);
      out += "\n\nWRITE-OFF: " + wo.writeOffCategory + " on " + ts(wo.timestamp);
    }

    show(out);
  } catch (e) { show(e.reason || e.message); }
}

// Helpers
function val(id)  { return document.getElementById(id).value.trim(); }
function show(msg){ document.getElementById("output").innerText = msg; }
function ts(n)    { return new Date(Number(n) * 1000).toLocaleString(); } // unix seconds  readable date





