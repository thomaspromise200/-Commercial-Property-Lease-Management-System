# Commercial Property Lease Management System

A comprehensive Clarity smart contract system for managing commercial property leases with automated rent adjustments, tenant improvements, and common area maintenance charges.

## System Overview

This system consists of five interconnected Clarity contracts that handle all aspects of commercial property lease management:

1. **Property Management** (`property-management.clar`) - Property registration, ownership, and market values
2. **Lease Management** (`lease-management.clar`) - Lease creation, payments, and lifecycle management
3. **Market Analysis** (`market-analysis.clar`) - Automated rent adjustments based on market data
4. **Tenant Improvements** (`tenant-improvements.clar`) - TIA tracking and reimbursement workflows
5. **CAM Charges** (`cam-charges.clar`) - Common area maintenance expense allocation

## Key Features

### Market Rate Analysis & Rent Adjustments
- Automated rent calculations based on market data, CPI, or fixed percentages
- Historical rent tracking and adjustment validation
- Market comparables integration for accurate pricing

### Tenant Improvement Allowance (TIA)
- Project-based TIA tracking with milestone payments
- Automated reimbursement workflows with approval gates
- Budget management and overage protection

### Common Area Maintenance (CAM)
- Proportionate expense allocation based on square footage
- Monthly reconciliation and adjustment calculations
- Transparent expense tracking and reporting

### Lease Options & Renewals
- Automated option exercise with predefined terms
- Renewal calculations with market rate adjustments
- Extension handling with updated lease parameters

### Property Performance Analytics
- Investment return calculations (ROI, IRR, cash-on-cash)
- Occupancy tracking and vacancy analysis
- Revenue optimization insights

## Contract Architecture

### Data Structures
- Properties: ID, address, square footage, market value, owner
- Leases: Property ID, tenant, terms, rent, options, status
- Market Data: Comparable properties, adjustment factors, CPI data
- TIA Projects: Budget, milestones, payments, completion status
- CAM Expenses: Monthly charges, allocations, reconciliations

### Access Controls
- Property owners can manage their properties and approve major changes
- Tenants can view their lease details and submit TIA requests
- Market analysts can update comparable data and adjustment factors
- System administrators can manage global parameters

## Installation & Setup

### Prerequisites
- Clarinet CLI installed
- Node.js 18+ for testing
- Stacks blockchain testnet access

### Quick Start
\`\`\`bash
# Clone the repository
git clone <repository-url>
cd clarity-lease-management

# Install dependencies
npm install

# Run tests
npm test

# Deploy to testnet
clarinet deploy --testnet
\`\`\`

### Configuration
Update `Clarinet.toml` with your deployment settings and network configuration.

## Testing

The system includes comprehensive tests using Vitest:

\`\`\`bash
# Run all tests
npm test

# Run specific contract tests
npm test property-management
npm test lease-management
npm test market-analysis
npm test tenant-improvements
npm test cam-charges

# Run with coverage
npm run test:coverage
\`\`\`

## Usage Examples

### Property Registration
```clarity
(contract-call? .property-management register-property 
  "123 Main St, Suite 100" 
  u5000 
  u1000000)
