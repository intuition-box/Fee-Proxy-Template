// SPDX-License-Identifier: MIT
pragma solidity ^0.8.24;

library Errors {
    error IntuitionFeeProxy_NotWhitelistedAdmin();
    error IntuitionFeeProxy_InsufficientValue();
    error IntuitionFeeProxy_InvalidMultisigAddress();
    error IntuitionFeeProxy_InvalidMultiVaultAddress();
    error IntuitionFeeProxy_TransferFailed();
    error IntuitionFeeProxy_WrongArrayLengths();
    error IntuitionFeeProxy_ZeroAddress();
    error IntuitionFeeProxy_FeePercentageTooHigh();
    error IntuitionFeeProxy_ReceiverMismatch();
}
