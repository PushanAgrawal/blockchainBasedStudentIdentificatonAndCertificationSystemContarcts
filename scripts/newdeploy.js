const { ethers } = require("hardhat");

async function main() {
  const [deployer] = await ethers.getSigners();

  console.log("Deploying contracts with:", deployer.address);

  // ------------------------------------------------------
  // 1. Deploy TranscriptNFT
  // ------------------------------------------------------
  const TranscriptNFT = await ethers.getContractFactory("TranscriptNFT");
  const transcriptNFT = await TranscriptNFT.deploy();

  await transcriptNFT.waitForDeployment();
  const transcriptNFTAddress = await transcriptNFT.getAddress();

  console.log("TranscriptNFT deployed at:", transcriptNFTAddress);

  // ------------------------------------------------------
  // 2. Deploy StudentLedger with TranscriptNFT address
  // ------------------------------------------------------
  const StudentLedger = await ethers.getContractFactory("StudentLedger");
  const studentLedger = await StudentLedger.deploy(transcriptNFTAddress);

  await studentLedger.waitForDeployment();
  const studentLedgerAddress = await studentLedger.getAddress();

  console.log("StudentLedger deployed at:", studentLedgerAddress);

  // ------------------------------------------------------
  // 3. Transfer ownership of TranscriptNFT → StudentLedger
  // ------------------------------------------------------
  console.log("Transferring ownership of TranscriptNFT to StudentLedger...");

  const tx = await transcriptNFT.transferOwnership(studentLedgerAddress);
  await tx.wait();

  console.log("Ownership transferred!");
  console.log("New owner of TranscriptNFT:", await transcriptNFT.owner());
}

main().catch((error) => {
  console.error(error);
  process.exitCode = 1;
});
