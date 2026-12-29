// SPDX-License-Identifier: MIT
pragma solidity 0.8.24;

import {IERC20} from "./interfaces/IERC20.sol";

abstract contract MiniERC20 is IERC20 {
    /*//////////////////////////////////////////////////////////////
                         ERRORS
    //////////////////////////////////////////////////////////////*/
    error MiniERC20__ZeroAddress();
    error MiniERC20__InsufficientBalance(
        address account,
        uint256 balance,
        uint256 needed
    );
    error MiniERC20__InsufficientAllowance(
        address spender,
        uint256 allowance,
        uint256 needed
    );
    error MiniERC20__PermitExpired(uint256 deadline);
    error MiniERC20__InvalidSignature(address recoveredSigner);
    error MiniERC20__MalleableSignature();

    /*//////////////////////////////////////////////////////////////
                             STATE VARIABLES
    //////////////////////////////////////////////////////////////*/
    string public constant name = "Mini AMM LP";
    string public constant symbol = "MINI-LP";
    uint8 public constant decimals = 18;

    uint256 public totalSupply;
    mapping(address => uint256) public balanceOf;
    mapping(address => mapping(address => uint256)) public allowance;
    mapping(address => uint256) public nonces;
    bytes32 public immutable DOMAIN_SEPARATOR;
    bytes32 public constant PERMIT_TYPEHASH =
        keccak256(
            "Permit(address owner,address spender,uint256 value,uint256 nonce,uint256 deadline)"
        );

    /*//////////////////////////////////////////////////////////////
                             FUNCTIONS
    //////////////////////////////////////////////////////////////*/
    constructor() {
        DOMAIN_SEPARATOR = keccak256(
            abi.encode(
                keccak256(
                    "EIP712Domain(string name,string version,uint256 chainId,address verifyingContract)"
                ),
                keccak256(bytes(name)),
                keccak256(bytes("1")),
                block.chainid,
                address(this)
            )
        );
    }
    function approve(address _spender, uint256 _value) external returns (bool) {
        _approve(msg.sender, _spender, _value);
        return true;
    }
    function transfer(address _to, uint256 _value) external returns (bool) {
        _transfer(msg.sender, _to, _value);
        return true;
    }
    function transferFrom(
        address _from,
        address _to,
        uint256 _value
    ) external returns (bool) {
        if (allowance[_from][msg.sender] != type(uint256).max) {
            if (allowance[_from][msg.sender] < _value)
                revert MiniERC20__InsufficientAllowance(
                    msg.sender,
                    allowance[_from][msg.sender],
                    _value
                );
            allowance[_from][msg.sender] -= _value;
        }
        _transfer(_from, _to, _value);
        return true;
    }
    function permit(
        address _owner,
        address _spender,
        uint256 _value,
        uint256 _deadline,
        uint8 _v,
        bytes32 _r,
        bytes32 _s
    ) external {
        if (_deadline < block.timestamp)
            revert MiniERC20__PermitExpired(_deadline);
        bytes32 digest = keccak256(
            abi.encodePacked(
                "\x19\x01",
                DOMAIN_SEPARATOR,
                keccak256(
                    abi.encode(
                        PERMIT_TYPEHASH,
                        _owner,
                        _spender,
                        _value,
                        nonces[_owner]++,
                        _deadline
                    )
                )
            )
        );
        if (
            (_v != 27 && _v != 28) ||
            uint256(_s) >
            0x7fffffffffffffffffffffffffffffff5d576e7357a4501ddfe92f46681b20a0
        ) revert MiniERC20__MalleableSignature();
        address recoveredAddress = ecrecover(digest, _v, _r, _s);
        if (recoveredAddress == address(0) || recoveredAddress != _owner)
            revert MiniERC20__InvalidSignature(recoveredAddress);
        _approve(_owner, _spender, _value);
    }
    function _transfer(address _from, address _to, uint256 _value) private {
        if (_value > balanceOf[_from])
            revert MiniERC20__InsufficientBalance(
                _from,
                balanceOf[_from],
                _value
            );
        if (_to == address(0)) revert MiniERC20__ZeroAddress();
        balanceOf[_from] -= _value;
        balanceOf[_to] += _value;
        emit Transfer(_from, _to, _value);
    }
    function _approve(
        address _owner,
        address _spender,
        uint256 _value
    ) private {
        if (_spender == address(0)) revert MiniERC20__ZeroAddress();
        allowance[_owner][_spender] = _value;
        emit Approval(_owner, _spender, _value);
    }
    function _mint(address _to, uint256 _value) internal {
        totalSupply += _value;
        balanceOf[_to] += _value;
        emit Transfer(address(0), _to, _value);
    }
    function _burn(address _from, uint256 _value) internal {
        if (_value > balanceOf[_from])
            revert MiniERC20__InsufficientBalance(
                _from,
                balanceOf[_from],
                _value
            );
        totalSupply -= _value;
        balanceOf[_from] -= _value;
        emit Transfer(_from, address(0), _value);
    }
}
