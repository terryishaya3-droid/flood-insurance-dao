
A decentralized autonomous organization built on the Stacks blockchain that provides community-driven flood insurance coverage for regions affected by flooding disasters. The system pools member contributions, validates claims through community governance, and distributes payouts to verified flood victims.

## Overview

This smart contract establishes a transparent, trustless insurance mechanism where:

- Members contribute STX tokens to build a shared insurance pool
- Policy holders pay premiums for coverage against flood damage
- Claims are submitted with evidence and validated by DAO members through voting
- Approved claims receive automatic payouts from the pool
- All transactions and decisions are recorded immutably on-chain

## Core Features

### Pool Management
- Members deposit funds to capitalize the insurance pool
- Track total pool balance and individual member contributions
- Withdraw unused contributions when departing the DAO

### Policy Administration
- Purchase flood insurance policies with customizable coverage amounts
- Pay periodic premiums to maintain active coverage
- Policies expire if premiums aren't paid within grace periods

### Claims Processing
- Submit claims with damage descriptions and supporting evidence
- Community members vote on claim legitimacy
- Automatic payout execution when claims reach approval threshold
- Rejection of fraudulent or insufficient claims

### Governance
- Democratic voting system for claim validation
- Adjustable voting thresholds for different decision types
- Role-based permissions for administrative functions

## Technical Architecture

The contract uses Clarity's data structures to maintain:
- **Member Registry**: Tracks all DAO participants and their contributions
- **Policy Records**: Stores active policies with coverage details
- **Claims Queue**: Manages submitted claims through validation workflow
- **Voting Records**: Records member votes on pending claims

## Getting Started

### Prerequisites
- Clarinet CLI installed
- Basic understanding of Clarity smart contracts
- Stacks wallet for testing

### Installation

```bash
clarinet check
clarinet test
```

### Running Tests

```bash
clarinet test
```

### Deployment

```bash
clarinet deploy --testnet
```

## Contract Functions

### Public Functions
- `join-pool`: Become a DAO member by contributing funds
- `purchase-policy`: Buy flood insurance coverage
- `pay-premium`: Make periodic premium payments
- `submit-claim`: File a claim for flood damage
- `vote-on-claim`: Cast vote for or against a claim
- `process-claim`: Execute approved claim payout

### Read-Only Functions
- `get-pool-balance`: Check total pool funds
- `get-member-info`: View member contribution and status
- `get-policy-details`: Retrieve policy information
- `get-claim-status`: Check claim validation progress

## Security Considerations

- Minimum contribution requirements prevent spam
- Time locks on withdrawals prevent pool draining
- Voting thresholds ensure community consensus
- Maximum coverage limits protect pool solvency
- Premium calculations based on risk assessment

## Use Cases

1. **Rural Communities**: Villages prone to seasonal flooding pool resources
2. **Agricultural Protection**: Farmers protect crops from flood damage
3. **Urban Areas**: Residents in flood zones gain affordable coverage
4. **Disaster Relief**: Rapid response insurance for climate-vulnerable regions

## License

MIT License

# FloodDAO - Blockchain Flood Insurance DAO

## Overview

FloodDAO is a decentralized autonomous organization that provides automated flood insurance payouts based on verified disaster events. The system allows property owners to purchase insurance policies, stake tokens to participate in governance, and receive instant payouts when flood events are verified by authorized oracles.

## Key Features

### Policy Management
- Property owners can purchase flood insurance policies by paying premiums in STX
- Policies have configurable coverage amounts, durations, and geographic zones
- Automated policy expiration and renewal tracking
- Policy status monitoring (active, expired, claimed)

### Oracle-Based Disaster Verification
- Authorized oracles submit flood event data with severity levels
- Multi-oracle consensus mechanism for disaster validation
- Geographic zone-based event tracking
- Timestamped event records for audit trails

### Automated Payouts
- Instant claim processing when disasters are verified
- Payout amounts based on policy coverage and disaster severity
- One claim per policy per disaster event
- Claim history tracking for transparency

### DAO Governance
- Token holders can stake STX to participate in governance
- Voting power proportional to staked amounts
- Proposals for oracle management, premium rates, and coverage limits
- Quorum and approval thresholds for decision making

### Treasury Management
- Premium collection and reserve pool maintenance
- Automated reserve calculations based on outstanding policies
- Surplus distribution to stakers
- Emergency withdrawal controls for authorized administrators

## Smart Contract Architecture

The system consists of a single comprehensive smart contract (`flood-insurance-core.clar`) that handles:

1. **Policy Lifecycle**: Creation, renewal, expiration, and claim processing
2. **Oracle Network**: Oracle authorization, event submission, and verification
3. **Claims Engine**: Automated payout calculation and distribution
4. **Governance System**: Proposal creation, voting, and execution
5. **Treasury Operations**: Fund management, reserves, and distributions

## Technical Specifications

### Data Structures
- **Policies**: Coverage amount, zone, expiration, premium rate, claim status
- **Flood Events**: Location, severity, verification status, timestamp
- **Governance Proposals**: Type, parameters, vote counts, execution status
- **Staking Records**: Amount, timestamp, reward tracking

### Constants
- Minimum policy duration: 30 days
- Maximum coverage per policy: 100,000 STX
- Oracle verification threshold: 3 confirmations
- Governance quorum: 30% of staked tokens
- Approval threshold: 60% of votes cast

## Usage

### For Property Owners
1. Purchase a policy with desired coverage amount and zone
2. Pay premium based on coverage and risk assessment
3. Monitor policy status and renewal dates
4. Submit claims when flood events occur in your zone
5. Receive automatic payouts upon verification

### For Oracles
1. Get authorized by DAO governance
2. Monitor flood events in designated zones
3. Submit verified disaster data with severity levels
4. Maintain reputation through accurate reporting

### For Token Holders
1. Stake tokens to participate in governance
2. Create proposals for system improvements
3. Vote on active proposals
4. Earn rewards from premium surplus distribution

## Security Features

- Owner-only administrative functions
- Oracle authorization controls
- Duplicate claim prevention
- Reserve requirement validation
- Proposal execution safeguards
- Emergency pause mechanisms

## Development

Built with Clarity smart contract language on the Stacks blockchain, ensuring:
- Bitcoin-level security through Stacks consensus
- Transparent and auditable logic
- Immutable policy terms and payout rules
- Decentralized disaster verification

## Getting Started

```bash
# Check contract syntax
clarinet check

# Run test suite
npm test

# Deploy to devnet
clarinet deploy --devnet
```

## Configuration

The contract includes configurable parameters through governance:
- Premium rates by zone
- Coverage limits
- Oracle requirements
- Payout multipliers
- Governance thresholds

## License

MIT License - Open source flood insurance infrastructure for all.
