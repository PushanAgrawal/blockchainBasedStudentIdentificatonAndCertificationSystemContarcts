// SPDX-License-Identifier: MIT
pragma solidity ^0.8.20;

import "@openzeppelin/contracts/token/ERC721/extensions/ERC721URIStorage.sol";
import "@openzeppelin/contracts/access/Ownable.sol";

/// @title TranscriptNFT
/// @notice ERC721 token representing semester transcript certificates
contract TranscriptNFT is ERC721URIStorage, Ownable {
    uint256 private _tokenCounter;

    event TranscriptMinted(uint256 indexed tokenId, address indexed to, string uri);

    constructor() ERC721("SemesterTranscript", "TRNSC") Ownable(msg.sender) {
        _tokenCounter = 1; // start at 1
    }

    /// @notice Mint a new transcript NFT
    /// @param to Recipient address (student)
    /// @param tokenUri Metadata URI (e.g. IPFS link)
    function mintTranscript(address to, string calldata tokenUri)
        external
        onlyOwner
        returns (uint256)
    {
        uint256 tokenId = _tokenCounter++;
        _safeMint(to, tokenId);
        _setTokenURI(tokenId, tokenUri); // provided by ERC721URIStorage
        emit TranscriptMinted(tokenId, to, tokenUri);
        return tokenId;
    }
}

/// @title StudentLedger
/// @notice Manages universities, students, exams, and issues semester transcripts as NFTs, with controlled access for hiring companies
contract StudentLedger is Ownable {
    // Define Custom Errors at the top of StudentLedger
    error TranscriptIssuanceWindowClosed();
    error SemesterEndDateNotSet();
    error NotStudentsUniversity();

// Define the constant (60 days)
    uint256 public constant TRANSCRIPT_WINDOW_SECONDS = 60 days;
    TranscriptNFT public transcriptNFT;

    struct Student {
        string identifier;
        string name;
        address university;
        string detailsIpfs;
        uint256[] transcriptTokens;
    }

    struct University {
        string identifier;
        string name;
        string detailsIpfs;
        address[] students;
    }

    struct Exam {
        string dateOfExam;
        string identifier;
        address[] participants;
        address university;
        uint256 maxMarks;
    }

    struct Permission {
        uint256 expiresAt;  // timestamp when access expires
        bool granted;
    }

    mapping(address => Student) public students;
    mapping(address => University) public universities;
    mapping(string => Exam)    public exams;
    mapping(address => mapping(address => Permission)) public accessPermissions;
    // In StudentLedger
    // Mapping: University Address => Semester ID (string) => Semester End Timestamp
    mapping(address => mapping(string => uint256)) public universitySemesterEnds;

    address[] public universityList;

    event UniversityRegistered(address indexed uni);
    event StudentRegistered(address indexed student, address indexed uni);
    event ExamCreated(string indexed examId, address indexed uni);
    event TranscriptIssued(address indexed student, uint256 tokenId);
    event PermissionGranted(address indexed student, address indexed company, uint256 expiresAt);
    event PermissionRevoked(address indexed student, address indexed company);
    event SemesterEndDateSet(address indexed uni, string indexed semesterId, uint256 endDate);

    modifier onlyUniversity() {
        require(bytes(universities[msg.sender].identifier).length != 0, "Not a registered university");
        _;
    }

    modifier onlyStudent(address student) {
        require(msg.sender == student, "Only the student can call this");
        _;
    }

    constructor(address nftAddress) Ownable(msg.sender) {
        require(nftAddress != address(0), "Invalid NFT address");
        transcriptNFT = TranscriptNFT(nftAddress);
    }

    function registerUniversity(
        address uniAddress,
        string calldata name,
        string calldata identifier,
        string calldata detailsIpfs
    ) external onlyOwner {
        require(uniAddress != address(0), "Zero address");
        require(bytes(universities[uniAddress].identifier).length == 0, "Already registered");
        universities[uniAddress] = University({
            identifier: identifier,
            name: name,
            detailsIpfs: detailsIpfs,
            students: new address[](0)
        });
        universityList.push(uniAddress);
        emit UniversityRegistered(uniAddress);
    }

    function registerStudent(
        address studentAddress,
        string calldata identifier,
        string calldata name,
        string calldata detailsIpfs
    ) external onlyUniversity {
        require(studentAddress != address(0), "Zero address");
        require(bytes(students[studentAddress].identifier).length == 0, "Student already registered");
        Student storage s = students[studentAddress];
        s.identifier = identifier;
        s.name = name;
        s.university = msg.sender;
        s.detailsIpfs = detailsIpfs;
        universities[msg.sender].students.push(studentAddress);
        emit StudentRegistered(studentAddress, msg.sender);
    }

    function addExam(
        string calldata dateOfExam,
        string calldata examId,
        address[] calldata participants,
        uint256 maxMarks
    ) external onlyUniversity {
        require(bytes(exams[examId].identifier).length == 0, "Exam ID exists");
        exams[examId] = Exam({
            dateOfExam: dateOfExam,
            identifier: examId,
            participants: participants,
            university: msg.sender,
            maxMarks: maxMarks
        });
        emit ExamCreated(examId, msg.sender);
    }

    function setSemesterEndTimestamp(string calldata semesterId, uint256 endTimestamp)
    external
    onlyUniversity
    {
    require(endTimestamp > 0, "Invalid timestamp");
    // Optionally check if timestamp is not in the future (though universities might set it proactively)
    // require(endTimestamp <= block.timestamp, "End date must be past or present");

    universitySemesterEnds[msg.sender][semesterId] = endTimestamp;
    emit SemesterEndDateSet(msg.sender, semesterId, endTimestamp);
    }

    function issueSemesterTranscript(
    address studentAddress,
    string calldata semesterId, // Renamed 'semester' to 'semesterId' for clarity
    string calldata metadataIpfs
    // Note: Removed string calldata issuedDate as it's implied by block.timestamp/metadata
) external onlyUniversity {
    // 1. Check student association and university active status (via onlyUniversity modifier)
    if (students[studentAddress].university != msg.sender) revert NotStudentsUniversity();

    // 2. Retrieve Semester End Anchor Date
    uint256 semesterEndTimestamp = universitySemesterEnds[msg.sender][semesterId];
    if (semesterEndTimestamp == 0) revert SemesterEndDateNotSet();

    // 3. *** TIME-BASED FRAUD PREVENTION CHECK ***
    uint256 deadline = semesterEndTimestamp + TRANSCRIPT_WINDOW_SECONDS;

    if (block.timestamp > deadline) {
        revert TranscriptIssuanceWindowClosed();
    }

    // 4. Mint and record
    uint256 tokenId = transcriptNFT.mintTranscript(studentAddress, metadataIpfs);
    students[studentAddress].transcriptTokens.push(tokenId);
    emit TranscriptIssued(studentAddress, tokenId);
    }

    // function issueSemesterTranscript(
    //     address studentAddress,
    //     string calldata semester,
    //     string calldata issuedDate,
    //     string calldata metadataIpfs
    //     // bytes32 /* transcriptHash */
    // ) external onlyUniversity {
    //     require(students[studentAddress].university == msg.sender, "Not student's university");
    //     uint256 tokenId = transcriptNFT.mintTranscript(studentAddress, metadataIpfs);
    //     students[studentAddress].transcriptTokens.push(tokenId);
    //     emit TranscriptIssued(studentAddress, tokenId);
    // }

    function grantAccess(address company, uint256 durationSeconds)
        external
        onlyStudent(msg.sender)
    {
        require(company != address(0), "Zero address");
        uint256 expiry = block.timestamp + durationSeconds;
        accessPermissions[msg.sender][company] = Permission({ expiresAt: expiry, granted: true });
        emit PermissionGranted(msg.sender, company, expiry);
    }

    function revokeAccess(address company) external onlyStudent(msg.sender) {
        require(accessPermissions[msg.sender][company].granted, "No active permission");
        delete accessPermissions[msg.sender][company];
        emit PermissionRevoked(msg.sender, company);
    }

    function getUniversities() external  view returns (address[] memory) {
        return universityList;
    }

    function getUniversityStudents() external view onlyUniversity returns (address[] memory) {
        return universities[msg.sender].students;
    }

    function getStudentTranscripts(address studentAddress)
        external
        view
        returns (uint256[] memory)
    {
        if (msg.sender != studentAddress) {
            require(
                accessPermissions[studentAddress][msg.sender].granted &&
                block.timestamp <= accessPermissions[studentAddress][msg.sender].expiresAt,
                "Access not granted or expired"
            );
        }
        return students[studentAddress].transcriptTokens;
    }

    function getExam(string calldata examId) external view returns (Exam memory) {
        return exams[examId];
    }
}
