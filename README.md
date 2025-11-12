# AidPath

**Transparent Blockchain Charity Donation Platform**

AidPath is a decentralized charity donation contract designed to ensure transparency, milestone-based accountability, and verifiable fund utilization. It enables organizers to create and manage charity campaigns, while donors can contribute with full visibility of progress and fund usage.

## Key Features

* **Charity Registration:** Organizers can register new campaigns with funding goals, categories, and deadlines.
* **Transparent Donations:** Contributors can donate STX with optional anonymity and personal messages.
* **Milestone Tracking:** Campaigns are structured into goals that require verification before funds can be withdrawn.
* **Proof of Work:** Organizers must submit evidence of milestone completion for admin review.
* **Admin Oversight:** Platform administrators verify milestones, approve campaigns, and manage platform fees.
* **Withdrawal Logic:** Funds can only be released after verified milestones, ensuring donor trust.
* **Comprehensive Records:** Donation logs, contribution histories, and campaign progress are fully on-chain and queryable.

## Contract Components

* **Maps:**

  * `charity-campaigns` stores campaign details.
  * `contributor-records` tracks donor contributions.
  * `campaign-goals` manages milestones and their statuses.
  * `fund-disbursements` records fund releases.
  * `contribution-log` logs every donation with timestamps and messages.

* **Data Variables:**

  * `campaign-counter` tracks total campaigns.
  * `platform-admin` defines the administrator.
  * `service-fee` defines the platform’s fee percentage.

## Core Functions

* `register-charity` allows organizers to create campaigns.
* `donate` enables STX donations with optional anonymity.
* `add-milestone` and `submit-milestone-evidence` manage campaign goals.
* `verify-milestone` grants admin-level approval for verified progress.
* `withdraw-funds` permits controlled fund disbursement post-verification.
* `verify-charity` and `update-charity-status` handle admin verification and status updates.

## Read-Only Queries

Functions such as `get-charity`, `get-milestone`, `get-charity-progress`, and `can-withdraw-funds` provide real-time campaign visibility and progress metrics.
