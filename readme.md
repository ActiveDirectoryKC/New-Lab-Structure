# New Lab Structure

Every single person that works with Active Directory has their own environment configuration solutions, this is mine, there are many like it, there are many better than it, but this one is mine.

## Disclaimers

- DO NOT RUN THIS IS PRODUCTION
- READ THIS ENTIRE README BEFORE RUNNING
- This script WILL likely contain code errors
- This script WILL implement some bad configurations
- This script IS NOT super efficience and can be slow
- This script WILL require internet access unless you specify the offline users file (sample-data folder)
- This does work in multi forest environments, but you have to run it in each domain, which is perfect for domain object population.

## Note

Whilst the script does allow implementation of misconfigurations you can choose NOT to do this and just use the script to populate your environment with realistic looking data.

## Requirements

- running as domain admin
- running with a PowerShell administration session
- PSRemoting enabled to allow Invoke-Command

## Script Purpose

I do a lot of testing, demos, learning and playing about with Active Directory, the one thing I do not like is test/dev environments that contain *user1* or *group1*, what I prefer are realistic looking environments with real names, groups, departments.

However, I do not mind the use of generic accounts to similulate admin or tiering accounts, such as domain-admin, helpdesk-admin etc.

The purpose of this script is to create a semi realistic looking environment and then allow the operator the ability to increas misconfigurations/vulnerabilities into the environent, such as DCSync, AdminSDHolder inheritance etc.

Once built you can use the script to test your SIEM alerting, PurpleKnight, PingCastle, BloodHound, Adalanche, Forest Druid, AD-Miner etc.

## What it doesn't do

There isn't much in the way of group policy configurations or benchmark alignments or hardening, this may come in a later release.

It also doesn't introduce any Active Directory Certificate Services (ADCS) configurations or misconfigurations but I do have another another script that does this and demonstrates ESC1.

## Default Environments

The following screenshots show the default configurations and attack path management views for a single domain controller domain running on Windows Server 2022.

*Ping Castle*

![PingCastle](./images/xx-pingcastle-before.jpg)

*Purple Knight*

![PurpleKnight](./images/xx-purpleknight-before.jpg)

*Adalanche*

![Adalanche](./images/xx-adalanche-before.jpg)

*BloodHound CE*

![BloodHound CE](./images/xx-bloodhound-before.jpg)

*Forest Druid*

![Forest Druid](./images/xx-forestdruid-before.jpg)

## Running The Script

For best results run the script directly on a domain controller in an administrative PowerShell console (it's only a lab environmen right...).

When running the script it will by default run with misconfigurations, quarantine, action acccount changes and configurations such as enabling recyle bin and KDS root key create disabled.

Review these and either set directory in the script or via the command line.

![defaults](./images/x1-script-defaults.jpg)

Sizing, the environment has several environment sizes pre-configured, you can select one of these or make your own, but, be warned the script is not super efficienct so 1,000,000 users may take a very very long time.

![defaults](./images/x2-script-defaults.jpg)

When ran you will be prompted for a top level OU, I use this structure to keep the original organization unit structure intact (I do this in product environments also).

This will become the root of your environment, everything will be created underneath (except domain level misconfigurations).

![start run](./images/x3-script-defaults.jpg)

Once complete it will look like this (glorious)

![structure](./images/x4-script-structure.jpg)

## Tiering

Minimal tiering is done in the environment, this will be implemented in a later version, but the structure and example content is there (roles + capability groups).

## Misconfigurations Post Deployment

This isn't great... but it is fun for testing or learning about misconfigurations and putting some of those into practice.

*Ping Castle*

![PingCastle](./images/xx-pingcastle-after.jpg)

*Purple Knight*

![PurpleKnight](./images/xx-purpleknight-after.jpg)

*Adalanche*

![Adalanche](./images/xx-adalanche-after.jpg)

*BloodHound CE*

![BloodHound CE](./images/xx-bloodhound-after.jpg)

*BloodHound CE - AD

*Forest Druid*

![Forest Druid](./images/xx-forestdruid-after.jpg)

![Forest Druid](./images/xx-forestdruid-after-02.jpg)

*Ping Castle*

![PingCastle](./images/xx-pingcastle-after.jpg)

*Purple Knight*

![PurpleKnight](./images/xx-purpleknight-after.jpg)

*Adalanche*

![Adalanche](./images/xx-adalanche-after.jpg)

*BloodHound CE*

![BloodHound CE](./images/xx-bloodhound-after.jpg)

*BloodHound CD - AD-miner*

![BloodHound CE - AD-Miner](./images/xx-ad-miner.jpg)

![BloodHound CE - AD-Miner](./images/xx-ad-miner-01.jpg)

![BloodHound CE - AD-Miner](./images/xx-ad-miner-02.jpg)

## Script Functions (only the interesting ones)

Most of the misconfigurations relate to what can be found in a PingCastle or PurpleKnight report, with ACL configurations being set to flag in Adalance, BloodHound CE and Forest Druid.

**Add-AccountToCertPublishers**

Adds a standard user account to Cert Publishers group.

**Add-ComputerToOperatorGroup**

Adds a stadnard computer to an operator group, if using a real ATTACK-BOX, allows escalating to role using PSEXEC.

**Add-SPNToPrivilegedAccount**

Sets up SPN to allow for potential kerberoasting.

**Add-StandardAccountToDomainAdmin**

Adds a standard user to domain admins.

**Add-StandardAccountToOperatorGroup**

Adds a standard user to account operators group.

**Add-StandardAccountToDistributedComUsers**

Adds a standard user to distributed com users groups.

**Add-StandardAccountToPerformanceLogUsers**

Adds a standard user to performance log users.

**Add-StandardAccountToProtectedUsers**

Adds a standard user to protected users, this isn't actually a misconfiguration of privilege? May remove this later.

**Confirm-ADRecycleBin**

Checks whether the AD recycle bin is enabled and if not enables it.

**Confirm-AnonymousADAccess**

Enables anonymous access.

**Confirm-AttackBox**

If using a real ATTACK-BOX attacks will be created using it, if not then a computer object will be created and used.

**Confirm-CSuite**

Creates the C level.

**Confirm-EnterpriseAppG***

Create enteprise application, groups, test and service accounts.

**Confirm-GMSAs**

Creates required gMSAs and groups.

**Confirm-KDSRootKey**

Creates KDS root key if required.

**Confirm-NewComputerUserOU**

Redirects the new user/computer location using redircmp and redirusr.

**Confirm-PasswordPolic***

Creates Fine Grained Password Policies and groups and breaks them.

**Confirm-ServiceAccounts**

Creates service accounts such as svc-sharepoint for kerberoasting.

**Confirm-SMB1**

Enables SMB 1 - requires reboot.

**Confirm-SMBSigning**

Disables SMB signing.

**Invoke-< account >Action**

Invokes changes using the relevant action account.

**Move-ObjectsToQuarantine**

Moves random objects to quarantine if enabled.

**New-RealADUser**

Create a real looking user!

**Set-AdminCount**

Sets admincount=1 on a standard user.

**Set-AdminSDHolderDelegation**

Configured AdminSDHolder delgation.

**Set-ASREPRoastingOnAccount**

Disable kerberos pre-authentication required on account i.e. ASREP roasting.

**Set-ConstrainedDelegationToDC**

Configures constrained delegation to domain controller.

**Set-ConstrainedDelegationToDCWithProtrocolTransition**

Configures constrained delegation to domain controller using protocol transition.

**Set-CreateDeleteUserObjectRights**

Delegate rights to create/delete user objects.

**Set-DCOwner**

Set domain controller owner to standard user.

**Set-DCSyncRights**

Delegate DCSync rights (primary function).

**Set-DCSyncRightsToIT**

Delegate DCSync rights to member of the IT department.

**Set-DNSUpdatesToUnsecure**

Configure insecure DNS updates.

**Set-DSInstallReplicaRights**

Delegate install replica rights to standard account.

**Set-FGPPGroupToWrongType**

Break a Fine Grained Password Policy group.

**Set-FullControlOnDC**

Delegate full controll to domain controller to standard user.

**Set-FullControlOnKrbtg**

Delegate full controll on krbtgt to standard user.

**Set-GuestAccountToEnabled**

Enable Guest Account.

**Set-LowEncryptionOnComputer**

Set low encryption on a computer account.

**Set-LowEncryptionOnUsers**

Enable low encryption on user account.

**Set-MimikatzSPN**

Create the SPN that a Mimikatz DCShadow attack leaves behind.

**Set-PasswordResetRights**

Delegate password reset rights.

**Set-PermissionsOnAdminSDHolder**

Set permissions on AdminSDHolder.
