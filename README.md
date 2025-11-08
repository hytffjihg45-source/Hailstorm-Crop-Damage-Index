# Hailstorm Crop Damage Index

A parametric hail risk cover system using radar-derived MESH (Maximum Expected Size of Hail) and severe weather reports to provide automated insurance payouts for crop damage.

## Overview

The Hailstorm Crop Damage Index is a blockchain-based parametric insurance solution that leverages real-time radar data to trigger automatic payouts when hail events exceed specified thresholds over insured agricultural areas. This system eliminates the need for traditional claim adjusters by using objective, verifiable weather data.

## System Architecture

The system consists of three interconnected smart contracts:

### 1. Radar Severity Oracle
Manages the ingestion and validation of radar-derived hail metrics including:
- **MESH (Maximum Expected Size of Hail)**: Provides hail size estimates in millimeters
- **POH (Probability of Hail)**: Grid-based probability values
- **Dual-pol signatures**: Advanced radar polarimetric data for enhanced detection
- **Cell tracking**: Storm cell trajectory and intensity monitoring

### 2. Exposure Overlay
Handles the spatial and temporal aspects of insured coverage:
- **Field boundaries**: Geographic polygon definitions of insured crop areas
- **Crop phenology weighting**: Adjusts sensitivity based on crop growth stage
- **Coverage validation**: Ensures fields are properly registered and within coverage periods
- **Risk scoring**: Calculates exposure levels based on crop type and development phase

### 3. Hail Trigger Payouts
Executes the parametric insurance logic:
- **MESH exceedance detection**: Monitors when hail size exceeds policy thresholds
- **Polygon intersection**: Determines which insured fields are affected
- **Payout calculation**: Computes claim amounts based on severity and coverage terms
- **Automated disbursement**: Triggers payments when conditions are met

## How It Works

1. **Policy Creation**: Farmers register their fields with geographic boundaries, crop types, and coverage parameters
2. **Premium Collection**: Policy premiums are collected and held in the contract
3. **Event Detection**: The radar oracle continuously receives and validates severe weather data
4. **Threshold Evaluation**: When MESH values exceed policy thresholds over insured areas, the system automatically triggers
5. **Payout Execution**: Eligible policyholders receive immediate payouts based on the severity and their coverage terms

## Key Features

- **Objective Triggers**: Uses verifiable radar data instead of subjective damage assessments
- **Instant Payouts**: Automated claims processing within hours of a qualifying event
- **Transparent Logic**: All rules and calculations are publicly auditable on the blockchain
- **No Moral Hazard**: Payouts are based on weather events, not actual crop damage
- **Cost Efficient**: Eliminates overhead of traditional claims adjusting

## Use Cases

- **Row Crop Protection**: Coverage for corn, soybeans, wheat, and other field crops
- **Specialty Crop Insurance**: High-value crops like fruits, vegetables, and vineyards
- **Multi-Peril Coverage**: Can be combined with other parametric triggers (drought, freeze, flood)
- **Reinsurance Backing**: Provides transparent, data-driven risk transfer for reinsurers

## Technical Implementation

This project is built using:
- **Clarity**: Smart contract language for the Stacks blockchain
- **Clarinet**: Development environment and testing framework
- **Radar Data Sources**: Integration points for NEXRAD, dual-pol radar networks
- **Geographic Libraries**: Polygon intersection and spatial analysis utilities

## Contract Specifications

### Radar Severity Oracle
- Ingests timestamped radar observations with geographic coordinates
- Validates data source authenticity
- Maintains historical record of severe weather events
- Provides query interface for other contracts

### Exposure Overlay
- Stores field polygons with WKT (Well-Known Text) format
- Tracks crop calendars and phenology stages
- Calculates vulnerability factors based on crop development
- Manages policy activation and expiration

### Hail Trigger Payouts
- Evaluates MESH thresholds against insured locations
- Calculates payout multipliers based on severity tiers
- Manages policy reserves and premium pools
- Executes automated disbursements to policyholders

## Benefits

**For Farmers:**
- Fast payouts reduce financial stress during crop recovery
- Predictable coverage terms with no claim disputes
- Affordable premiums due to reduced administrative costs

**For Insurers:**
- Reduced loss adjustment expenses
- Improved risk modeling with granular radar data
- Automated underwriting and claims processing
- Real-time portfolio monitoring

**For the Industry:**
- Increases insurance accessibility in underserved markets
- Provides verifiable data for risk pricing
- Enables innovative coverage structures
- Supports climate adaptation strategies

## Development Status

This project is in active development. Core contract functionality is implemented with comprehensive testing coverage.

## License

MIT License - see LICENSE file for details

## Contributing

Contributions are welcome! Please submit pull requests with clear descriptions of changes and ensure all tests pass before submission.

## Contact

For questions, partnership inquiries, or technical support, please open an issue in this repository.
