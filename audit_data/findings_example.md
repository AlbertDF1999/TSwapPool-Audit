[H-1] Storing the password on-chain makes it visible to anyone

Description: All data on-chain is visible to anyone and can be read directly from the blockchain. The PasswordStore::s_password variable is intended to be private and get accessed through the PasswordStore::getPassword function, which is intended to be called by the owner of the contract.

We show one such method of reading data off chain below.

Impact: Anyone can read the password, severly breaking the functionality of the protocol.

Proof of Concept: The below test case shows how anyone can read the password directly from the blockchain.

Create a locally running chain

 make anvil
Deploy the cotract to the chain

 make deploy
Run the storage tool

We use 1 because that's the slot where s_password is located

    cast storage 0x5FbDB2315678afecb367f032d93F642f64180aa3 1
You'll get an output that looks like this: 0x6d7950617373776f726400000000000000000000000000000000000000000014

you can just paste that hex to a string with:

    cast parse-bytes32-string 0x6d7950617373776f726400000000000000000000000000000000000000000014
You'll get the answer:

    myPassword
Recommended Mitigation: Due to this the overall architecture of the contract be rethought. One could encrypt the password on-chain. This would require the user to remember another password off-chain to decrypt the password. However, you'd also likely want to remove the view function as you wouldn't want the user to accidentally send a transaction with the password that decrypts your password.

Likelyhood and impact:
Impact: High
Likelyhood: High
Severity: High
[H-2] PasswordStore::setPassword has no access controls, meaning a non-owner can change the password.
Description: PasswordStorage::setPassword is an external function. Anyone can call it and get access to it. The purpose of the contract is that only the owner can invoke the PasswordStorage::setPassword function, so he is the only one who can change the current password.

@>  //@audit There are no access controls
    function setPassword(string memory newPassword) external {
        s_password = newPassword;
        emit SetNetPassword();
    }
Impact: Anyone can set/change the password of the contract, severely bereaking the contract intended functionality.

Proof of Concept: And the following to the PasswordStore.t.sol test file.

      function test_anyone_can_set_password(address randomAddress) public {
        vm.assume(randomAddress != owner);
        vm.prank(randomAddress);
        string memory expectedPassword = "abc123";
        passwordStore.setPassword(expectedPassword);

        vm.prank(owner);
        string memory actualPassword = passwordStore.getPassword();
        assertEq(expectedPassword, actualPassword);
    }
Recommended Mitigation: Add an access control conditional to the PasswordStorage::setPassword function.

    if (msg.sender != owner) {
        revert PasswordStore__notOwner();
    }
Likelyhood and impact:
Impact: High
Likelyhood: High
Severity: High
[S-#] TITLE The PasswordStorage::getPassword natspec indicates a parameter that doesn't exist, causing the natspec to be
incorrect

Description:

    //@audit there is no newPassword argument
    function getPassword() external view returns (string memory) {
The PasswordStorage::getPassword function has the signature getPassword() which the natspec says it should be getPassword(string)

Impact: The nastspec is incorrect

Recommended Mitigation: Remove the incorrect natspec line.

-   *@param newPassword The new password to set.
Likelyhood and impact:
Impact: None
Likelyhood: High?
Severity: Informational/Gas/Non-crits