// SPDX-License-Identifier: MIT
pragma solidity ^0.8.0;

contract FileStorage {
    mapping(address => string[]) private userFiles;

    event FileUploaded(address indexed user, string cid);

    function uploadFile(string memory _cid) public {
        userFiles[msg.sender].push(_cid);
        emit FileUploaded(msg.sender, _cid);
    }

    function getFiles(address user) public view returns (string[] memory) {
        return userFiles[user];
    }
}
