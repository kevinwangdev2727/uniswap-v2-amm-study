// SPDX-License-Identifier: MIT
pragma solidity 0.8.24;

import {Test} from "forge-std/Test.sol";
import {MiniERC20} from "../src/MiniERC20.sol";

contract MiniERC20Harness is MiniERC20 {
    function mint(address _to, uint256 _value) external {
        _mint(_to, _value);
    }
    function burn(address _from, uint256 _value) external {
        _burn(_from, _value);
    }
}

contract MiniERC20Test is Test {
    address public USER;
    address public USER2 = makeAddr("user2");
    address public SPENDER = makeAddr("spender");
    uint256 public constant AMOUNT = 100 ether;
    uint256 public constant PARTIAL_AMOUNT = 10 ether;

    uint256 internal userPk = 0xA11CE;
    uint256 internal attackerPk = 0xBAD;
    address internal RELAYER = makeAddr("relayer");

    uint256 internal constant SECP256K1N =
        0xFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFEBAAEDCE6AF48A03BBFD25E8CD0364141;

    MiniERC20Harness public token;

    /*//////////////////////////////////////////////////////////////
                             MODIFIERS
    //////////////////////////////////////////////////////////////*/
    modifier firstMint() {
        token.mint(USER, AMOUNT);
        _;
    }
    modifier approvePartial() {
        vm.prank(USER);
        token.approve(SPENDER, PARTIAL_AMOUNT);
        _;
    }

    /*//////////////////////////////////////////////////////////////
                             FUNCTIONS
    //////////////////////////////////////////////////////////////*/
    function setUp() external {
        token = new MiniERC20Harness();
        USER = vm.addr(userPk);
    }

    /** Basic */
    function testMetadata() public view {
        assertEq(token.name(), "Mini AMM LP");
        assertEq(token.symbol(), "MINI-LP");
        assertEq(token.decimals(), 18);
    }
    function testMintIncreasesBalanceAndTotalSupply() public {
        token.mint(USER, AMOUNT);
        assertEq(token.balanceOf(USER), AMOUNT);
        assertEq(token.totalSupply(), AMOUNT);
    }
    function testMintToZeroAddressIsAllowed() public {
        token.mint(address(0), AMOUNT);
        assertEq(token.balanceOf(address(0)), AMOUNT);
        assertEq(token.totalSupply(), AMOUNT);
    }
    function testBurnDecreasesBalanceAndTotalSupply() public {
        token.mint(USER, AMOUNT);
        token.burn(USER, AMOUNT - PARTIAL_AMOUNT);
        assertEq(token.balanceOf(USER), PARTIAL_AMOUNT);
        assertEq(token.totalSupply(), PARTIAL_AMOUNT);
    }
    function testBurnRevertsWhenAmountExceedsBalance() public {
        token.mint(USER, AMOUNT);
        vm.expectRevert(
            abi.encodeWithSelector(
                MiniERC20.MiniERC20__InsufficientBalance.selector,
                USER,
                AMOUNT,
                AMOUNT + PARTIAL_AMOUNT
            )
        );
        token.burn(USER, AMOUNT + PARTIAL_AMOUNT);
    }

    /** transfer / approve / transferFrom */
    function testTransferMovesBalance() public firstMint {
        vm.prank(USER);
        token.transfer(USER2, PARTIAL_AMOUNT);
        assertEq(token.balanceOf(USER), AMOUNT - PARTIAL_AMOUNT);
        assertEq(token.balanceOf(USER2), PARTIAL_AMOUNT);
        assertEq(token.totalSupply(), AMOUNT);
    }
    function testTransferRevertsWhenAmountExceedsBalance() public firstMint {
        vm.prank(USER);
        vm.expectRevert(
            abi.encodeWithSelector(
                MiniERC20.MiniERC20__InsufficientBalance.selector,
                USER,
                AMOUNT,
                AMOUNT + PARTIAL_AMOUNT
            )
        );
        token.transfer(USER2, AMOUNT + PARTIAL_AMOUNT);
    }
    function testTransferRevertsWhenRecipientIsZeroAddress() public firstMint {
        vm.prank(USER);
        vm.expectRevert(MiniERC20.MiniERC20__ZeroAddress.selector);
        token.transfer(address(0), AMOUNT);
    }
    function testTransferToSelfKeepsBalance() public firstMint {
        vm.prank(USER);
        token.transfer(USER, AMOUNT);
        assertEq(token.balanceOf(USER), AMOUNT);
        assertEq(token.totalSupply(), AMOUNT);
    }
    function testTransferZeroAmountIsAllowed() public firstMint {
        vm.prank(USER);
        token.transfer(USER2, 0);
        assertEq(token.balanceOf(USER), AMOUNT);
        assertEq(token.balanceOf(USER2), 0);
    }
    function testApproveSetsAllowance() public approvePartial {
        assertEq(token.allowance(USER, SPENDER), PARTIAL_AMOUNT);
    }
    function testApproveOverwritesAllowance() public approvePartial {
        vm.prank(USER);
        token.approve(SPENDER, AMOUNT);
        assertEq(token.allowance(USER, SPENDER), AMOUNT);
    }
    function testApproveRevertsWhenSpenderIsZeroAddress() public {
        vm.prank(USER);
        vm.expectRevert(MiniERC20.MiniERC20__ZeroAddress.selector);
        token.approve(address(0), AMOUNT);
    }
    function testTransferFromMovesBalanceAndDecreasesAllowance()
        public
        firstMint
        approvePartial
    {
        vm.prank(SPENDER);
        token.transferFrom(USER, USER2, PARTIAL_AMOUNT - 5 ether);
        assertEq(token.balanceOf(USER), AMOUNT - PARTIAL_AMOUNT + 5 ether);
        assertEq(token.balanceOf(USER2), PARTIAL_AMOUNT - 5 ether);
        assertEq(token.allowance(USER, SPENDER), 5 ether);
    }
    function testTransferFromRevertsWhenAmountExceedsAllowance()
        public
        firstMint
        approvePartial
    {
        vm.prank(SPENDER);
        vm.expectRevert(
            abi.encodeWithSelector(
                MiniERC20.MiniERC20__InsufficientAllowance.selector,
                SPENDER,
                PARTIAL_AMOUNT,
                AMOUNT
            )
        );
        token.transferFrom(USER, USER2, AMOUNT);
    }
    function testTransferFromDoesNotDecreaseInfiniteAllowance()
        public
        firstMint
    {
        vm.prank(USER);
        token.approve(SPENDER, UINT256_MAX);
        vm.prank(SPENDER);
        token.transferFrom(USER, USER2, PARTIAL_AMOUNT);
        assertEq(token.allowance(USER, SPENDER), UINT256_MAX);
        assertEq(token.balanceOf(USER), AMOUNT - PARTIAL_AMOUNT);
    }

    /** permit */
    function _signPermit(
        uint256 pk,
        address spender,
        uint256 value,
        uint256 deadline
    ) internal view returns (uint8 v, bytes32 r, bytes32 s) {
        bytes32 digest = keccak256(
            abi.encodePacked(
                "\x19\x01",
                token.DOMAIN_SEPARATOR(),
                keccak256(
                    abi.encode(
                        token.PERMIT_TYPEHASH(),
                        USER,
                        spender,
                        value,
                        token.nonces(USER),
                        deadline
                    )
                )
            )
        );
        (v, r, s) = vm.sign(pk, digest);
        return (v, r, s);
    }
    function testPermitSetsAllowanceAndIncrementsNonce() public {
        uint256 userNonce = token.nonces(USER);
        (uint8 v, bytes32 r, bytes32 s) = _signPermit(
            userPk,
            SPENDER,
            PARTIAL_AMOUNT,
            block.timestamp + 1 days
        );
        vm.prank(RELAYER);
        token.permit(
            USER,
            SPENDER,
            PARTIAL_AMOUNT,
            block.timestamp + 1 days,
            v,
            r,
            s
        );
        assertEq(token.allowance(USER, SPENDER), PARTIAL_AMOUNT);
        assertEq(token.nonces(USER), userNonce + 1);
    }
    function testPermitRevertsWhenSignatureIsReplayed() public {
        (uint8 v, bytes32 r, bytes32 s) = _signPermit(
            userPk,
            SPENDER,
            PARTIAL_AMOUNT,
            block.timestamp + 1 days
        );
        vm.startPrank(RELAYER);
        token.permit(
            USER,
            SPENDER,
            PARTIAL_AMOUNT,
            block.timestamp + 1 days,
            v,
            r,
            s
        );
        vm.expectPartialRevert(MiniERC20.MiniERC20__InvalidSignature.selector);
        token.permit(
            USER,
            SPENDER,
            PARTIAL_AMOUNT,
            block.timestamp + 1 days,
            v,
            r,
            s
        );
        vm.stopPrank();
    }
    function testPermitRevertsWhenDeadlineHasPassed() public {
        uint256 deadline = block.timestamp + 1 days;
        (uint8 v, bytes32 r, bytes32 s) = _signPermit(
            userPk,
            SPENDER,
            PARTIAL_AMOUNT,
            deadline
        );
        vm.warp(block.timestamp + 100 days);
        vm.prank(RELAYER);
        vm.expectRevert(
            abi.encodeWithSelector(
                MiniERC20.MiniERC20__PermitExpired.selector,
                deadline
            )
        );
        token.permit(USER, SPENDER, PARTIAL_AMOUNT, deadline, v, r, s);
    }
    function testPermitRevertsWhenSignedByWrongKey() public {
        (uint8 v, bytes32 r, bytes32 s) = _signPermit(
            attackerPk,
            SPENDER,
            PARTIAL_AMOUNT,
            block.timestamp + 1 days
        );
        vm.prank(RELAYER);
        vm.expectRevert(
            abi.encodeWithSelector(
                MiniERC20.MiniERC20__InvalidSignature.selector,
                vm.addr(attackerPk)
            )
        );
        token.permit(
            USER,
            SPENDER,
            PARTIAL_AMOUNT,
            block.timestamp + 1 days,
            v,
            r,
            s
        );
    }
    function testPermitRevertsWhenAmountIsTampered() public {
        (uint8 v, bytes32 r, bytes32 s) = _signPermit(
            userPk,
            SPENDER,
            PARTIAL_AMOUNT,
            block.timestamp + 1 days
        );
        vm.prank(RELAYER);
        vm.expectPartialRevert(MiniERC20.MiniERC20__InvalidSignature.selector);
        token.permit(USER, SPENDER, AMOUNT, block.timestamp + 1 days, v, r, s);
    }
    function testPermitRevertsWhenOwnerIsZeroAddress() public {
        vm.prank(RELAYER);
        vm.expectRevert(
            abi.encodeWithSelector(
                MiniERC20.MiniERC20__InvalidSignature.selector,
                address(0)
            )
        );
        token.permit(
            address(0),
            SPENDER,
            PARTIAL_AMOUNT,
            block.timestamp + 1 days,
            27,
            bytes32(0),
            bytes32(0)
        );
    }
    function testPermitRevertsWhenSignatureIsMalleable() public {
        (uint8 v, bytes32 r, bytes32 s) = _signPermit(
            userPk,
            SPENDER,
            PARTIAL_AMOUNT,
            block.timestamp + 1 days
        );
        bytes32 malleableS = bytes32(SECP256K1N - uint256(s));
        uint8 malleableV = v == 27 ? 28 : 27;
        vm.prank(RELAYER);
        vm.expectRevert(MiniERC20.MiniERC20__MalleableSignature.selector);
        token.permit(
            USER,
            SPENDER,
            PARTIAL_AMOUNT,
            block.timestamp + 1 days,
            malleableV,
            r,
            malleableS
        );
    }
}
