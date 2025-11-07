# Energy Price Hedging Contracts

## Summary

This PR introduces two Clarity smart contracts that enable agricultural operators to hedge against volatile electricity prices for irrigation pumping operations:

1. **Energy Index Oracle** (`energy-index.clar`) - Manages locational electricity price data with multi-oracle aggregation
2. **Hedge Payouts** (`hedge-payouts.clar`) - Implements cash-settled derivative contracts for price risk mitigation

## Motivation

Agricultural irrigation operations face unpredictable electricity costs due to volatile pricing, particularly during peak growing seasons. These contracts provide transparent, blockchain-based instruments that allow farmers and irrigation districts to transfer price risk and stabilize operating expenses.

## Technical Implementation

### Energy Index Oracle

- **Multi-Oracle Architecture**: Supports multiple authorized price feed providers to ensure data reliability
- **Price Aggregation**: Automatically averages submissions from different oracles for consensus pricing
- **Historical Tracking**: Records daily price statistics for trend analysis and settlement verification  
- **Validation Layer**: Enforces minimum oracle counts and data freshness requirements

**Key Features:**
- Authorization management for oracle providers
- Timestamp-based price submission with location specificity
- Configurable validation parameters (oracle count, validity period)
- Read-only query functions for price retrieval and verification

### Hedge Payouts

- **Contract Lifecycle**: Pending → Active → Settled states with enforced transitions
- **Collateral Management**: Automated locking and release of participant collateral
- **Settlement Mechanics**: Cash-settled payouts based on observed vs. strike prices
- **Fee Structure**: Platform fees in basis points to sustain operations

**Key Features:**
- Two-party contract creation with counterparty acceptance
- Collateralization requirements (150% default ratio)
- Time-locked maturity with block-height verification
- Position tracking for all contract participants

## Contract Specifications

### Lines of Code
- `energy-index.clar`: 179 lines
- `hedge-payouts.clar`: 147 lines
- **Total**: 326 lines of production Clarity code

###Error Handling
Both contracts implement comprehensive error codes for:
- Authorization failures
- Invalid parameters
- Collateral insufficiency
- Contract state violations
- Timing constraints

### Testing
Unit test scaffolds generated for both contracts using Clarinet test framework.

## Security Considerations

- **Access Controls**: Contract owner permissions for administrative functions
- **State Validation**: Assertions prevent invalid state transitions
- **Arithmetic Safety**: Bounds checking on all calculations
- **No Cross-Contract Calls**: Simplified architecture reduces attack surface

## Deployment Readiness

- ✅ Contracts pass Clarinet syntax validation
- ✅ Proper error handling implemented
- ✅ Read-only functions for transparency
- ✅ Configuration management for parameters
- ✅ No trait dependencies or external calls

## Future Enhancements

- Oracle reputation scoring
- Secondary market for contract trading
- Multi-settlement currency support
- Weather derivative integration
- Analytics dashboard for participants

## Testing Instructions

```bash
# Syntax check
clarinet check

# Run test suite
clarinet test

# Console interaction
clarinet console
```

## Documentation

Comprehensive README.md included with:
- Problem statement and solution overview
- Use case scenarios
- Technical architecture details
- Getting started guide
- Risk considerations

---

**Contracts**: `energy-index.clar`, `hedge-payouts.clar`  
**Framework**: Clarity 2.0 on Stacks blockchain  
**Development Tool**: Clarinet 3.4.0
