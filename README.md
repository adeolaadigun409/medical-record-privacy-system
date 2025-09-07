# Medical Record Privacy System

A blockchain-based system for secure medical record management with privacy-preserving patient consent and access control mechanisms built on the Stacks blockchain.

## Overview

The Medical Record Privacy System consists of two main smart contracts:

1. **Patient Consent Manager Contract** - Manages patient consent for medical data access
2. **Access Control Registry Contract** - Controls and audits access to medical records

## Features

### Patient Consent Manager Contract
- **Consent Management**: Patients can grant and revoke consent for data access
- **Granular Permissions**: Fine-grained control over what data can be accessed
- **Time-bound Access**: Temporary consent with automatic expiration
- **Emergency Access**: Override mechanisms for emergency medical situations
- **Audit Trail**: Complete log of all consent changes and access attempts

### Access Control Registry Contract
- **Role-based Access**: Different access levels for doctors, nurses, administrators
- **Institution Management**: Hospital and clinic registration and verification
- **Access Logging**: Comprehensive audit trail of all data access
- **Compliance Reporting**: Generate reports for HIPAA and other regulations
- **Data Encryption**: Integration with encryption systems for data protection

## Installation

### Prerequisites
- [Clarinet](https://github.com/hirosystems/clarinet)
- [Node.js](https://nodejs.org/) (v16 or later)
- [Git](https://git-scm.com/)

### Setup
1. Clone the repository:
```bash
git clone https://github.com/adeolaadigun409/medical-record-privacy-system.git
cd medical-record-privacy-system
```

2. Install dependencies:
```bash
npm install
```

3. Verify contract syntax:
```bash
clarinet check
```

## Usage Examples

### Grant Medical Access
```clarity
(contract-call? .patient-consent-manager grant-consent 
  'SP1DOCTOR123 
  "view-basic-records" 
  u86400)
```

### Access Medical Record
```clarity
(contract-call? .access-control-registry request-access 
  'SP1PATIENT456 
  "medical-history")
```

## Security Considerations

- Zero-knowledge proofs for privacy preservation
- Cryptographic signatures for data integrity
- Role-based access control with multi-factor authentication
- Compliance with HIPAA, GDPR, and other privacy regulations

## License

This project is licensed under the MIT License.

## Support

For support and questions:
- Create an issue on GitHub
- Contact the development team

## Acknowledgments

- Healthcare privacy standards organizations
- HIPAA compliance frameworks
- Open source security community
