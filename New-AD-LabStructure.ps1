<#
.SYNOPSIS
    This script automates the creation and configuration of an Active Directory lab environment, including organizational units (OUs), user accounts, groups, and various configurations.

    updates: 
        2025-09-01 - last step setting up minimal environmet size       
        2025-09-02 - created new-workstation function
        2025-09-03 - working on departments - if not in csuite include all etc
        2025-09-04 - csuite and departments - fix-testing entries
        2025-09-05 - done confirm-enterprise applications (maybe this should be create-)?
        2025-09-17 - fixed enterprise app gpos
        2025-09-17 - invoke-serviceaccounts tested, svc-pam? what to do? right now just department groups.
                        new pam groups? Confidential? 
        2025-09-17 - added new PAM groups - TLP etc
        2025-09-23 - fixed test account
        2025-09-24 - invoke-desktop actions - reworked and updated to support new format
        2025-09-24 - fixed offline user data file
        2025-09-25 - v6
        2025-09-28 - helpdesk - updated to BaseLevel
        2025-09-29 - server actions
        2025-09-29 - checking zero objects returned
        2025-09-29 - dept group members
        2025-09-29 - network admins - can't do anything without elevating to privilege role holder like backup, print, server,
        2025-10-01 - domain admin done
        2025-10-01 - addded attack box check
        2025-10-01 - misconfigurations edited to use it admins
        2025-10-01 - updated all misconfigurations and tested - run 1 ok
        2025-10-01 - reset default values
        2025-10-02 - Distributed COM Users group or Performance Log Users group
        2025-10-02 - Set-ResourceBasedConstrainedDelegationDomainController
        2025-10-04 - line 737 - 1394
        2025-10-06 - modified and formatted scripts to fix inconsistencies in my code i.e. () and <space>{
        2025-10-09 - Set-DSInstallReplicaRights
        2025-10-12 - I messed up and broke the handling for Get-XX where no object is returned, such as checking for a group, should be fixed.

        #todo 
        **need to make sure that IT admins have people assigned, perhaps 10 members at least?


.DESCRIPTION
    This script is designed to set up an Active Directory lab environment with a predefined structure and data. It includes the following tasks:
    - Configures the base domain and OUs.
    - Creates and configures user accounts, including action accounts and service accounts.
    - Sets up group policies and links them to appropriate OUs.
    - Configures various security settings and permissions.
    - Implements misconfigurations for testing purposes.
    - Enables the AD Recycle Bin and configures KDS root key.
    - Moves objects to quarantine OUs if specified.
    - Configures DNS settings and creates DNS records.
    - Sets up constrained delegation and DCSync rights.
    - Configures SMB settings and enables SMB1 if required.
    - Creates and configures gMSA accounts and grants necessary permissions.
    - Sets up password policies and fine-grained password policies.
    - Configures group policy filter groups and restriction groups.
    - Creates and configures role groups and department groups.
    - Sets various security settings, including ASREP roasting and constrained delegation to domain controllers.
    - Configures full control permissions on various objects, including domain controllers and user accounts.
    - Enables and configures the guest account if required.
    - Configures low encryption settings on users and computers.
    - Sets up SPNs for service accounts and computers.

    Requirements:
    - Active Directory module
    - Run as administrator on a domain controller
    - PSRemoting enabled on the domain controller 
      - Enable-PSRemoting -Force

.PARAMETER domainBase
    The base domain name for the Active Directory environment.

.PARAMETER continueOnError
    A boolean parameter to determine whether to continue execution if an error occurs.

.PARAMETER showAllActions
    A boolean parameter to enable or disable detailed output of all actions performed by the script.

.PARAMETER enableRecycleBin
    A boolean parameter to enable or disable the Active Directory Recycle Bin.

.PARAMETER quarantineObjects
    A boolean parameter to enable or disable the quarantine of objects.

.PARAMETER implementADConfigurationChanges
    A boolean parameter to enable or disable the implementation of Active Directory configuration changes.

.PARAMETER implementChangeActions
    A boolean parameter to enable or disable the implementation of default actions.

.PARAMETER implementMisconfigurations
    A boolean parameter to enable or disable the implementation of misconfigurations for testing purposes.

.PARAMETER offlineUserData
    A string parameter specifying the path to offline user data for creating user accounts.

.PARAMETER passwordDefault
    A string parameter specifying the default password for user accounts.

.PARAMETER attackBox
    A string parameter specifying the computer account to be used for attack simulations.

.NOTES
    Author: dcdiagfix
    Date: February 25, 2025
    Version: 1.0
    This script is intended for lab use only and should not be used in production environments.

.EXAMPLE
    .\Create-ActiveDirectory-Lab-Structure&Data-2025.ps1 -domainBase "lab.local" -continueOnError $true -showAllActions $false -enableRecycleBin $true -quarantineObjects $false -implementADConfigurationChanges $true -implementChangeActions $true -implementMisconfigurations $false -offlineUserData "C:\UserData" -passwordDefault "Welcome2025!" -attackBox "ATTACK-BOX"
    This command runs the script to set up the Active Directory lab environment with the specified parameters.
#>

#requires -RunAsAdministrator
#requires -Modules ActiveDirectory

param (
    [string]$domainBase = "",
    [ValidateSet("Small", "Medium", "Large", "Enterprise")]
    [string]$environmentSize = "large",
    [string]$offlineUserData = "",    
    [string]$passwordDefault = "",
    [string]$attackBox = "", #if this doesn't exist, a computer account will be created to setup attacks    
    [bool]$enableRecycleBin = $false,
    [bool]$quarantineObjects = $false,
    [bool]$implementActionAccountChange = $false,
    [bool]$implementADConfigurationChanges = $false,  
    [bool]$implementMisconfigurations = $false,    
    [bool]$showAllActions = $false,          
    [bool]$continueOnError = $true
)


########################################################################
#user configurable options

#user country codes, see https://randomuser.me/api for supported country codes
#using only english names 
$userCountryCodes = "GB,IE,NZ,US"

if ($passwordDefault -eq "") { 
    $passwordDefault = "Welcome2025!"
}

if ($null -eq $attackBox -or $attackBox -eq "") {
    $attackBox = "ATTACK-BOX"
}

#environment sizes
switch ($environmentSize.ToLower()) {
    "small" {
        $maxEmployees = 20      
        $maxDepartments = 5  
        $maxOnboardingActions = 5
        $maxOffboardingActions = 5                         
        $maxQuarantine = 1
        $maxEnterpriseApps = 5        
        $maxWorkstations = 20  
        $envSizeFactor = 1
    }
    "medium" {
        $maxEmployees = 1000        
        $maxDepartments = 30
        $maxOnboardingActions = 100
        $maxOffboardingActions = 50                         
        $maxQuarantine = 20
        $maxEnterpriseApps = 10  
        $maxWorkstations = 600  
        $envSizeFactor = 2
    }
    "large" {
        $maxEmployees = 5000        
        $maxOnboardingActions = 500 
        $maxOffboardingActions = 250                         
        $maxQuarantine = 50
        $maxEnterpriseApps = 15  
        $maxWorkstations = 3000 
        $envSizeFactor = 3
    }
    "enterprise" {
        $maxEmployees = 20000        
        $maxOnboardingActions = 2000 
        $maxOffboardingActions = 1000                         
        $maxQuarantine = 200
        $maxEnterpriseApps = 25    
        $maxWorkstations = 12000 
        $envSizeFactor = 4
    }
    default {
        $maxEmployees = 100      
        $maxDepartments = 20  
        $maxOnboardingActions = 25
        $maxOffboardingActions = 10                         
        $maxQuarantine = 5
        $maxEnterpriseApps = 5        
        $maxWorkstations = 75  
        $envSizeFactor = 1
    }
}

#end user configurable options
########################################################################

#functions
Function Add-AccountToCertPublishers {
    try {
        $userToAction = $null
        $userToAction = Get-ADUser -Filter { (Enabled -eq $true) -and (Department -eq "IT") } -SearchBase $ouEmployees -SearchScope OneLevel
        $userToAction = $userToAction | Get-Random

        try {
            if ($null -ne $userToAction) {
                $certGroup = Get-ADGroup -Identity "Cert Publishers"

                Add-ADGroupMember -Identity "$($certGroup.SamAccountName)" -Members $userToAction.SamAccountName                             
                Write-Host "      + cert publishers group updated"
                Write-Host "        + account added: $($userToAction.SamAccountName)"               
            }
        }
        catch {
            Write-Host "      - could not update cert publishers group" -ForegroundColor Red
        }
    }
    catch {
        #not worth exiting
        Write-Host "      - could not update cert publishers group (no accounts to add)" -ForegroundColor Red
    }
}

Function Add-ComputerToOperatorGroup {
    try {
        
        if ($attackBox -eq "") {
            $computerToAction = $null
            $computerToAction = Get-ADComputer -Filter { Enabled -eq $True } -Properties Enabled -SearchBase $ouWorkstations
            $computerToAction = Get-Random                   
        }
        else {
            try {
                $computerToAction = Get-ADComputer -Identity $attackBox
            }
            catch {
            }
        }

        try {
            if ($null -ne $computerToAction) {
                #$operatorGroup = Get-ADGroup -Filter {(Name -like "*operators*")} | Where-Object {$_.DistinguishedName -like "*builtin*"} | Get-Random
                $operatorGroup = Get-ADGroup "Account Operators"

                Add-ADGroupMember -Identity "$($operatorGroup.SamAccountName)" -Members $computerToAction.SamAccountName                             
                Write-Host "      + operator group updated: $($operatorGroup.SamAccountName)"
                Write-Host "        + account added: $($computerToAction.SamAccountName)"               
            }
        }
        catch {
            Write-Host "      - could not update: $($operatorGroup.SamAccountName)" -ForegroundColor Red
        }
    }
    catch {
        #not worth exiting
        Write-Host "      - could not update operator group (no accounts to add)" -ForegroundColor Red
    }
}

Function Add-SPNToPrivilegedAccount {
    try {
        $userToAction = $null          

        $userToAction = Get-ADUser -Filter { (Enabled -eq $true) -and (Department -eq "IT") } -SearchBase $ouEmployees -SearchScope OneLevel

        $computerToAction = $null          
        $computerToAction = Get-ADComputer -Filter * -Properties Description -SearchBase $ouServers
        if ($computerToAction.count -gt 1) { 
            $computerToAction = $computerToAction | Get-Random
        } 

        $servicePrincipalName = $null    
        $servicePrincipalName = $servicePrincipalNames | Get-Random
            
        if ($null -ne $userToAction) {
            if ($userToAction.count -gt 1) { 
                $userToAction = $userToAction | Get-Random
            }   
            try {
                $servicePrincipalName = $servicePrincipalName + '/' + $computerToAction.DNSHostName
                Set-ADUser -Identity $userToAction -ServicePrincipalNames @{Add = "$servicePrincipalName" }
                Set-ADUser -Identity $userToAction -Add @{'adminCount' = 1 }
                    
                Write-Host "      + admin count and SPN set: $servicePrincipalName on $($userToAction.Name)"
            }
            catch {
                Write-Host "      - could not set admin count and SPN set: $servicePrincipalName on $($userToAction.Name)" -ForegroundColor Red
            }
        }
    }
    catch {
        Write-Host "      - could not set admin count and SPN (no accounts to edit)" -ForegroundColor Red
    }
} 

Function Add-StandardAccountToDomainAdmin {
    try {
        $userToAction = $null
        $userToAction = Get-ADUser -Filter { (Enabled -eq $true) -and (Department -eq "IT") } -SearchBase $ouEmployees -SearchScope OneLevel
        $userToAction = $userToAction | Get-Random

        try {
            if ($null -ne $userToAction) {
                Add-ADGroupMember -Identity "Domain Admins" -Members $userToAction.SamAccountName     
                Write-Host "      + domain admins group updated"                        
                Write-Host "        + adminCount set: $($userToAction.SamAccountName)"               
            }
        }
        catch {
            Write-Host ": $($userToAction.SamAccountName)" -ForegroundColor Red
        }
    }
    catch {
        #not worth exiting
        Write-Host "      - adminCount could not be set" -ForegroundColor Red
    }
}

Function Add-StandardAccountToOperatorGroup {
    try {
        $userToAction = $null
        $userToAction = Get-ADUser -Filter { (Enabled -eq $true) -and (Department -eq "IT") } -SearchBase $ouEmployees -SearchScope OneLevel
        $userToAction = $userToAction | Get-Random

        try {
            if ($null -ne $userToAction) {
                $operatorGroup = Get-ADGroup -Filter { (Name -like "*operators*") } | Where-Object { $_.DistinguishedName -like "*builtin*" } | Get-Random

                Add-ADGroupMember -Identity "$($operatorGroup.SamAccountName)" -Members $userToAction.SamAccountName                             
                Write-Host "      + operator group updated: $($operatorGroup.SamAccountName)"
                Write-Host "        + account added: $($userToAction.SamAccountName)"               
            }
        }
        catch {
            Write-Host "      - could not update: $($operatorGroup.SamAccountName)" -ForegroundColor Red
        }
    }
    catch {
        #not worth exiting
        Write-Host "      - could not update operator group (no accounts to add)" -ForegroundColor Red
    }
}

Function Add-StandardAccountToDistributedComUsers {
    try {
        $userToAction = $null
        $userToAction = Get-ADUser -Filter { (Enabled -eq $true) -and (Department -eq "IT") } -SearchBase $ouEmployees -SearchScope OneLevel
        $userToAction = $userToAction | Get-Random

        try {
            if ($null -ne $userToAction) {
                $targetGroup = Get-ADGroup "Distributed COM Users"

                Add-ADGroupMember -Identity "$($targetGroup.SamAccountName)" -Members $userToAction.SamAccountName                             
                Write-Host "      + distributed coms users group updated: $($targetGroup.SamAccountName)"
                Write-Host "        + account added: $($userToAction.SamAccountName)"               
            }
        }
        catch {
            Write-Host "      - could not update: $($targetGroup.SamAccountName)" -ForegroundColor Red
        }
    }
    catch {
        #not worth exiting
        Write-Host "      - could not update distributed com users group (no accounts to add)" -ForegroundColor Yellow
    }
}

Function Add-StandardAccountToPerformanceLogUsers {
    try {
        $userToAction = $null
        $userToAction = Get-ADUser -Filter { (Enabled -eq $true) -and (Department -eq "IT") } -SearchBase $ouEmployees -SearchScope OneLevel
        $userToAction = $userToAction | Get-Random

        try {
            if ($null -ne $userToAction) {
                $targetGroup = Get-ADGroup "Performance Log Users"

                Add-ADGroupMember -Identity "$($targetGroup.SamAccountName)" -Members $userToAction.SamAccountName                             
                Write-Host "      + performance log users group updated: $($targetGroup.SamAccountName)"
                Write-Host "        + account added: $($userToAction.SamAccountName)"               
            }
        }
        catch {
            Write-Host "      - could not update: $($targetGroup.SamAccountName)" -ForegroundColor Red
        }
    }
    catch {
        #not worth exiting
        Write-Host "      - could not update performance log users group (no accounts to add)" -ForegroundColor Yellow
    }
}

Function Add-StandardAccountToProtectedUsers {
    try {
        $userToAction = $null
        $userToAction = Get-ADUser -Filter { (Enabled -eq $true) -and (Department -eq "IT") } -SearchBase $ouEmployees -SearchScope OneLevel 
        $userToAction = $userToAction | Get-Random 

        try {
            if ($null -ne $userToAction) {
                $protectedUsersGroup = Get-ADGroup -Identity "Protected Users"

                Add-ADGroupMember -Identity "$($protectedUsersGroup.SamAccountName)" -Members $userToAction.SamAccountName                             
                Write-Host "      + protected users group updated"
                Write-Host "        + account added: $($userToAction.SamAccountName)"               
            }
        }
        catch {
            Write-Host "      - could not update protected users group" -ForegroundColor Red
        }
    }
    catch {
        #not worth exiting
        Write-Host "      - could not update protected users group (no accounts to add)" -ForegroundColor Red
    }
}

Function Confirm-ActionAccounts {
    #this is little bit ott, loop through all accounts and figured out where they should located
    foreach ($actionAccount in $actionAccounts) {

        $accountName = $actionAccount.AccountName
        $accountUPN = $accountName + "@" + $domainSuffix
        $accountTier = $actionAccount.Tier
        $accountTierGroup = $actionAccount.TierGroup

        $accountCheck = $false


        $tierAccountOUTarget = ($tieringOUs | Where-Object { ($_.Tier -eq $accountTier) -and ($_.Code -eq "tierAccountsAdmin") }).DN

        if ($null -eq $tierAccountOUTarget) {
            $tierAccountOUTarget = "OU=Admin,OU=Accounts,OU=Tier0,$baseOUAdmin"
        }

        try {
            Get-ADUser -Identity $accountName  | Out-Null  
            $accountCheck = $true
        }
        catch {
            $accountCheck = $false
        }

        if ($accountCheck -eq $true) {
            Write-Host "  + action account already exists: $accountName"
        }
        elseif ($accountCheck -eq $false) {
            try {                                        
                New-ADUser -Name $accountName -SamAccountName $accountName -UserPrincipalName  $accountUPN -Enabled $True -PasswordNeverExpires $True -ChangePasswordAtLogon $False -Path $tierAccountOUTarget -AccountPassword (ConvertTo-SecureString $passwordDefault -AsPlainText -Force)
                                                                                                                                                                                     
                Write-Host "  + created action account: $accountName"                                        

                Start-Sleep -Seconds 2 

                $accountCheck = $true
            }
            catch {
                Write-Host "  - could not create action account: $accountName" -ForegroundColor Red

                if ($continueOnError -eq $false) {
                    Write-Host "    - continue on error set to false, exiting" -ForegroundColor Red                    
                    Exit
                }
            }
        }

        if ($accountCheck -eq $true) {            

            try {
                if ((Get-ADGroupMember -Identity $accountTierGroup).SamAccountName -contains $accountName) {
                    Write-Host "    + $accountName already a member of $accountTierGroup"
                } 
                else {
                    Write-Host "    + $accountName is NOT a member of $accountTierGroup"

                    try {
                        Add-ADGroupMember -Identity $accountTierGroup -Members $accountName
                        
                        Write-Host "    + $accountName added to $accountTierGroup" 
                    }
                    catch {
                        Write-Host "    - $accountName could not be added to $accountTierGroup" -ForegroundColor Red

                        if ($continueOnError -eq $false) {
                            Write-Host "    - continue on error set to false, exiting" -ForegroundColor Red                    
                            Exit
                        }
                    }
                }
            }
            catch {
                Write-Host "    - $accountName could not be added to $accountTierGroup" -ForegroundColor Red

                if ($continueOnError -eq $false) {
                    Write-Host "    - continue on error set to true, exiting" -ForegroundColor Red                    
                    Exit
                }
            }        
        }               
    }
}

Function Confirm-ADRecycleBin {
    #get the Recycle Bin Feature Status
    $recycleBin = Get-ADOptionalFeature -Filter { Name -like "Recycle Bin Feature" } 

    if ($recycleBin.EnabledScopes) {
        Write-Host "    + recycle bin is already enabled"        
    }
    else {
        Write-Host "    + recycle bin not enabled, enabling"

        try {
            Enable-ADOptionalFeature -Identity $recycleBin.ObjectGUID -Scope ForestOrConfigurationSet -Target (Get-ADForest).RootDomain -Confirm:$false | Out-Null

            Write-Host "    + recycle bin enabled"
            
        }
        catch {
            Write-Host "    - recycle bin could not be enabled" -ForegroundColor Red
        }
    }
}

Function Confirm-AnonymousADAccess {
    try {
        $confNC = ([ADSI]"LDAP://rootDSE").configurationNamingContext[0]
        $dirSVC = "CN=Directory Service,CN=Windows NT,CN=Services,$confNC"
        Set-ADObject -Identity $dirSVC -Replace @{'dsHeuristics' = '00000021' }
        $domPath = "AD:\$domainDN"
        $acl = Get-Acl -Path $domPath
        $objUser = New-Object System.Security.Principal.SecurityIdentifier("S-1-5-7")
        $rule = New-Object System.DirectoryServices.ActiveDirectoryAccessRule ($objUser, [System.DirectoryServices.ActiveDirectoryRights]::GenericRead, "Allow")
        $acl.AddAccessRule($rule)
        Set-Acl -Path $domPath -AclObject $acl

        Write-Host "      + anonymous access enabled"      
    }
    catch {
        Write-Host "      - anonymous access could not be enabled" -ForegroundColor Red
    }
}

Function Confirm-AttackBox {    
    try {
        $attackBoxCheck = Get-ADComputer -Identity $attackBox
        Write-Host "  + attackbox already exists: $attackBox" 
    }
    catch {
        $attackBoxCheck = $null
    }
    
    if ($null -eq $attackBoxCheck) {
        $attackBoxOU = "CN=Computers,$domainDN"
        try {
            New-ADComputer -Name $attackBox -Path $attackBoxOU
            Write-Host "  + created: $attackBox" 
        }
        catch {
            Write-Host "  - could not create attackbox: $attackBox" -ForegroundColor Red
            if (($continueOnError -eq $false) -and ($implementMisconfigurations -eq $true)) {                
                Write-Host "  - continue on error set to false, exiting" -ForegroundColor Red                    
                Exit
            }
        }
    }
}

Function Confirm-BaseOUs {
    foreach ($bOU in $baseOUS) {

        $ouFullPath = "OU=$($bOU.Name),$($bOU.Path)"
   
        #first check the baseOU
        $ouCheck = $null
        try {        
            $ouCheck = Get-ADOrganizationalUnit -Identity $ouFullPath 
        }
        catch {
            $ouCheck = $null
        }

        if ($null -eq $ouCheck) {           
            try {
                New-ADOrganizationalUnit -Name "$($bOU.Name)" -Path $bOU.Path -ProtectedFromAccidentalDeletion $false #-WhatIf    
                        
                Write-Host "  + created: $ouFullPath" #-ForegroundColor Green
            }
            catch {
                Write-Host "  - ou could not be created: $ouFullPath" -ForegroundColor Red
                Write-Host "  - cannot continue, exiting" -ForegroundColor Red  
                Exit
            }        
        }
        else {
            Write-Host "  + ou already exists: $ouFullPath"
        }
    }
}

Function Confirm-CapabilityGroups {    
    

    foreach ($cg in $CapabilityGroups) {
            
        $groupCheck = $null

        try {
            $groupCheck = Get-ADGroup -Identity $cg.GroupName 
        }
        catch {
            $groupCheck = $null
        }

    
        if ($null -eq $groupCheck) {
            try {
                New-ADGroup -Name $cg.GroupName -Description $cg.Description -GroupCategory Security -GroupScope DomainLocal -Path $ouCapabilityGroup | Out-Null #-WhatIf |
                
                Write-Host "  + capability group created: $($cg.GroupName)"
            }
            catch {
                Write-Host "  - capability group could not be created: $($cg.GroupName)" -ForegroundColor Red

                if ($continueOnError -eq $false) {
                    Write-Host "  - continue on error set to false, exiting" -ForegroundColor Red                    
                    Exit
                }
            }
        }
        elseif ($null -ne $groupCheck) {
            Write-Host "  + capability group already exists: $($cg.GroupName)"
        }
    }
}

Function Confirm-ConfidentialGroups {    
    foreach ($cg in $confidentialGroups) {
            
        $groupCheck = $null

        try {
            $groupCheck = Get-ADGroup -Identity $cg.Name 
        }
        catch {
            $groupCheck = $null
        }

        if ($null -eq $groupCheck) {
            try {
                New-ADGroup -Name $cg.Name -Description $cg.Description -GroupCategory Security -GroupScope DomainLocal -Path $ouConfidential | Out-Null #-WhatIf |
                
                Write-Host "  + pam group created: $($cg.Name)"
            }
            catch {
                Write-Host "  - pam group could not be created: $($cg.Name)" -ForegroundColor Red

                if ($continueOnError -eq $false) {
                    Write-Host "  - continue on error set to false, exiting" -ForegroundColor Red                    
                    Exit
                }
            }
        }
        elseif ($null -ne $groupCheck) {
            Write-Host "  + pam group already exists: $($cg.Name)"
        }
    }
}

Function Confirm-CSuite {
    $cSuite = $selectedDepartments | Where-Object { $_["Name"] -eq "C-Suite" }

    foreach ($role in $cSuite.Positions) {
        Write-Host "  + creating and verifying: $role"

        try {
            $existingCsuite = Get-ADUser -Filter { Enabled -eq $true -and Title -eq $role } -SearchBase $ouEmployees -SearchScope Subtree
        }
        catch {
            Write-Host "  - could not query for C-Suite members" -ForegroundColor Red

            if ($continueOnError -eq $false) {
                Write-Host "  - continue on error set to false, exiting" -ForegroundColor Red                    
                Exit
            } 
        }    

        if ($null -eq $existingCsuite) {              
            try {
                $randomUser = Get-ADUser -Filter { Enabled -eq $true } -Properties MemberOf -SearchBase $ouEmployees | Get-Random

                Write-Host "    + assigning C-Suite role: $($randomUser.SamAccountName)"
            }
            catch {
                Write-Host "    - could not query for random employee" -ForegroundColor Red

                if ($continueOnError -eq $false) {
                    Write-Host "    - continue on error set to false, exiting" -ForegroundColor Red                    
                    Exit
                } 
            }

            if ($null -ne $randomUser.MemberOf) {        
                #remove existing role groups
                foreach ($groupDN in $randomUser.MemberOf) {        
                    try {
                        Remove-ADGroupMember -Identity $groupDN -Members $randomUser.SamAccountName -Confirm:$false 
                    }
                    catch {
                        Write-Host "      - could not remove user from group: $groupDN" -ForegroundColor Red

                        if ($continueOnError -eq $false) {
                            Write-Host "      - continue on error set to false, exiting" -ForegroundColor Red                    
                            Exit
                        } 
                    }
                }
            }

            $uDepartment = Get-Random -InputObject ($selectedDepartments | Where-Object { $_.Name -ne "C-Suite" })
            $uDepartmentName = "C-Suite"
     
            try {
                Set-ADUser -Identity $randomUser -Replace @{
                    Department  = $uDepartmentName
                    Title       = $role
                    Description = $role
                }             

                Write-Host "      + updated department/title"
            }
            catch {
                Write-Host "      - could not update department/title: $($randomUser.SamAccountName)" -ForegroundColor Red

                if ($continueOnError -eq $false) {
                    Write-Host "      - continue on error set to false, exiting" -ForegroundColor Red                    
                    Exit
                }            
            }  

            try {
                Add-ADGroupMember -Identity "C-Suite" -Members $randomUser
                Write-Host "      + added to C-Suite role group"
            }
            catch {
                Write-Host "      - could not update department/title: $($randomUser.SamAccountName)" -ForegroundColor Red

                if ($continueOnError -eq $false) {
                    Write-Host "      - continue on error set to false, exiting" -ForegroundColor Red                    
                    Exit
                } 
            }

            try {
                Move-ADObject -Identity $randomUser -TargetPath $ouEmployeesVIP 
                Write-Host "      + moved to VIPs OU"
            }
            catch {
                Write-Host "      - could not move account to VIPs OU" -ForegroundColor Red

                if ($continueOnError -eq $false) {
                    Write-Host "      - continue on error set to false, exiting" -ForegroundColor Red                    
                    Exit
                } 
            }

        }
        else {
            Write-Host "    + C-Suite role already assigned: $role"
        }
    }
}

Function Confirm-DepartmentGroups {
    foreach ($dept in $selectedDepartments | Sort-Object { $_["Name"] }) {
        $deptParent = $dept["Name"]
        $positions = $dept["Positions"]

        #create main department group
        try {
            $deptParentGroup = Get-ADGroup -Filter { Name -eq $deptParent } -SearchBase $ouDepartments 
        }
        catch {
            $deptParentGroup = $null
        }

        if ($null -eq $deptParentGroup) {
            try {            
                New-ADGroup -Name $deptParent -Path $ouDepartments -GroupScope Global -GroupCategory Security -Description "$deptParent"
                Write-Host "  + department group created: $deptParent"
            }
            catch {
                Write-Host "  - department group could not be created: $deptParent" -ForegroundColor Red

                if ($continueOnError -eq $false) {
                    Write-Host "  - continue on error set to false, exiting" -ForegroundColor Red                    
                    Exit
                }
            }
        }
        else {
        
            Write-Host "  +  department group already exists: $deptParent"
        }

        if ($deptParent -ne "C-Suite") { 

            #loop through each position
            foreach ($position in $positions) {
        
                $deptRoleGroupName = "$deptParent - $position"
        
                try {
                    $deptRoleGroup = Get-ADGroup -Filter { Name -eq $deptRoleGroupName } -SearchBase $ouDepartments 
                }
                catch {
                    $deptRoleGroup = $null
                }

                if ($null -eq $deptRoleGroup) {                         
                    try {
                        New-ADGroup -Name $deptRoleGroupName -Path $ouDepartments -GroupScope Global -GroupCategory Security -Description "$deptRoleGroupName"
                        Write-Host "    + department role group created: $deptRoleGroupName"
                    }
                    catch {
                        Write-Host "    - department role group could not be created: $deptRoleGroupName" -ForegroundColor Red

                        if ($continueOnError -eq $false) {
                            Write-Host "    - continue on error set to false, exiting" -ForegroundColor Red                    
                            Exit
                        }
                    }

                    try {
                        Add-ADGroupMember -Identity $deptParent -Members $deptRoleGroupName 
                    }
                    catch {
                        Write-Host "      - department role group could not added to parent group: $deptName " -ForegroundColor Red

                        if ($continueOnError -eq $false) {
                            Write-Host "      - continue on error set to false, exiting" -ForegroundColor Red                    
                            Exit
                        }
                    }
                }
                else {
                    Write-Host "    + department role group already exists: $deptRoleGroupName"
                }
            }
        }
    }
}

Function Confirm-EnterpriseAppGroupMembers {
    $enterpriseAppUsersGroups = Get-ADGroup -Filter { Name -like "*-Users" } -SearchBase $ouGroups
    $enterpriseAppAdminGroups = Get-ADGroup -Filter { Name -like "*-Admins" } -SearchBase $ouGroups

    $usersToAdd = Get-ADUser -Filter * -SearchBase $ouEmployees -SearchScope Subtree 

    if ($null -eq $enterpriseAppUsersGroups) {               
        Write-Host "  - no enterprise app user groups found" -ForegroundColor Red
        break
    }

    if ($null -eq $usersToAdd) {               
        Write-Host "  - no users found" -ForegroundColor Red
        break
    }

    $adminsToAddCount = (1 * $envSizeFactor) 
    $usersToAddCount = (5 * $envSizeFactor)


    if (($null -ne $enterpriseAppUsersGroups) -and ($null -ne $usersToAdd)) {

        foreach ($enterpriseAppUserGroup in $enterpriseAppUsersGroups) {

            try {
                $usersToAddSelected = $usersToAdd | Get-Random -Count $usersToAddCount

                Add-ADGroupMember $enterpriseAppUserGroup -Members $usersToAddSelected
                Write-Host "    + added enterprise app users: $($enterpriseAppUserGroup.Name)"

            }
            catch {
                Write-Host "    - could not add enterprise app users: $($enterpriseAppGroup.Name)" -ForegroundColor Red
            }
        }


        foreach ($enterpriseAppAdminGroup in $enterpriseAppAdminGroups) {

            try {
                $adminsToAddSelected = $usersToAdd | Get-Random -Count $adminsToAddCount 

                Add-ADGroupMember $enterpriseAppAdminGroup -Members $adminsToAddSelected
                Write-Host "    + added enterprise app admins: $($enterpriseAppAdminGroup.Name)"

            }
            catch {
                Write-Host "    - could not add enterprise app admins: $($departmentAdminGroup.Name)" -ForegroundColor Red
            }
        }
    }
}

Function Confirm-EnterpriseApplications {
    #$enterpriseAppsEnvironments 
    #$enterpriseAppEnvironments = @("DEV", "QA", "PRD")
    #$osVersionsWindows = @("Windows Server 2016", "Windows Server 2019", "Windows Server 2022", "Windows Server 2025")
    #$osVersionsLinux = @("Ubuntu 22.04", "RHEL 9")

    foreach ($enterpriseApp in $selectedEnterpriseApps) {

        $appName = $enterpriseApp.Name
        $appCode = $enterpriseApp.Id
        $mainGroup = $appName

        Write-Host "  + creating enterprise app: $($enterpriseApp.Name)"

        try {
            $mainGroupObj = Get-ADGroup -Filter { Name -eq $mainGroup } -SearchBase $ouGroups
        }
        catch {
            $mainGroupObj = $null
        }

        if ($null -eq $mainGroupObj) {
            try {
                New-ADGroup -Name $mainGroup -GroupScope Global -GroupCategory Security -Description $appName -Path $ouGroups
            }
            catch {
                Write-Host "    - failed to create enterprise app group: $mainGroup" -ForegroundColor Red
                if ($continueOnError -eq $false) {
                    Write-Host "  - continue on error set to false, exiting" -ForegroundColor Red                    
                    Exit
                }
            }
        }
        
        $ouAppPath = "OU=$appName,$ouServers"

        Write-Host "    + creating enterprise app OU"

        try {
            $ouAppPathCheck = Get-ADOrganizationalUnit -Filter "Name -eq '$appName'" -SearchBase $ouServers
        }
        catch {
            $ouAppPathCheck = $null
        }

        if ($null -eq $ouAppPathCheck) {
            try {
                New-ADOrganizationalUnit -Name $appName -Path $ouServers      
            }
            catch {
                Write-Host "    - failed to create enterprise app server OU: $mainGroup" -ForegroundColor Red
                if ($continueOnError -eq $false) {
                    Write-Host "  - continue on error set to false, exiting" -ForegroundColor Red                    
                    Exit
                }
            }
        }

        Write-Host "    + creating enterprise app environments(DEV/QA/PRD)"

        foreach ($appEnv in $enterpriseAppsEnvironments) {

            $appGroups = @(        
                @{ Name = "$appName-$appEnv-Admins"; Desc = "$appName-$appEnv-Admins" }
                @{ Name = "$appName-$appEnv-Users"; Desc = "$appName-$appEnv-Users" }
                @{ Name = "$appName-$appEnv-Servers"; Desc = "$appName-$appEnv-Servers" }
            )

            Write-Host "      + environment($appEnv)"

            Write-Host "        + creating app groups"

            #create admin/user/server groups
            foreach ($appGroup in $appGroups) {        

                try {
                    $appGroupObj = Get-ADGroup -Filter "Name -eq '$($appGroup.Name)'"
                }
                catch {
                    $appGroupObj = $null
                }

                #create app group
                if ($null -eq $appGroupObj) {
                    try {
                        New-ADGroup -Name $appGroup.Name -GroupScope Global -GroupCategory Security -Description $appGroup.Desc -Path $ouGroups
                        Write-Host "          + created app group: $($appGroup.Name)"
                    }
                    catch {
                        Write-Host "          - failed to create app group: $($appGroup.Name)" -ForegroundColor Red
                        if ($continueOnError -eq $false) {
                            Write-Host "          - continue on error set to false, exiting" -ForegroundColor Red                    
                            Exit         
                        }
                    }
                }
                else {
                    Write-Host "          + app group already exists: $($appGroup.Name)"
                }

                #add to parent group
                try {
                    Add-ADGroupMember   -Identity $mainGroup -Members $appGroup.Name
                }
                catch {
                    Write-Host "          - failed to add app group to parent group: $mainGroup" -ForegroundColor Red
                    if ($continueOnError -eq $false) {
                        Write-Host "          - continue on error set to false, exiting" -ForegroundColor Red                    
                        Exit         
                    }
                }
            }

            #create service account user
            $svcSam = "SVC-$appCode-$appEnv"
            $svcUPN = "$svcSam@$domainSuffix"
            $svcDisplayName = "Service Account - $appName ($appEnv)"

            Write-Host "        + creating service account"

            try {
                $svcExists = Get-ADUser -Filter { SamAccountName -eq $svcSam } 
            }
            catch {
                $svcExists = $null
            }        

            if ($null -eq $svcExists) {
                try {
                    $svcParams = @{
                        Name              = $svcDisplayName
                        SamAccountName    = $svcSam
                        UserPrincipalName = $svcUPN
                        GivenName         = "$appName $appEnv"
                        Surname           = "ServiceAccount"
                        DisplayName       = $svcDisplayName
                        AccountPassword   = (ConvertTo-SecureString $passwordDefault -AsPlainText -Force)
                        Enabled           = $true
                        Path              = $ouTieringServiceAccounts
                        Description       = "Service Account - $appName ($appEnv)"
                        EmployeeID        = "999999"
                        OtherAttributes   = @{ employeeType = "ServiceAccount" }
                    }

                    New-ADUser @svcParams | Out-Null

                    Write-Host "          + app service account created: $svcSam"
                }
                catch {
                    Write-Host "          - service account could not be created: $svcSam" -ForegroundColor Red 
                    if ($continueOnError -eq $false) {
                        Write-Host "          - continue on error set to false, exiting" -ForegroundColor Red                    
                        Exit         
                    }
                }
            }
            else {
                Write-Host "          + service account already exists: $svcSam"
            }

            # Create test account user
            $tstSam = "TST-$appCode-$appEnv"
            $tstUPN = "$tstSam@$domainSuffix"
            $tstDisplayName = "Test Account - $appName ($appEnv)"

            Write-Host "        + creating test account"

            try {
                $tstExists = Get-ADUser -Filter { SamAccountName -eq $tstSam } 
            }
            catch {
                $tstExists = $null
            }

            if ($null -eq $tstExists) {
                try {
                    $tstParams = @{
                        Name              = $tstDisplayName
                        SamAccountName    = $tstSam
                        UserPrincipalName = $tstUPN
                        GivenName         = "$appName $appEnv"
                        Surname           = "TestAccount"
                        DisplayName       = $tstDisplayName
                        AccountPassword   = (ConvertTo-SecureString "Welcome2025!" -AsPlainText -Force)
                        Enabled           = $true
                        Path              = $ouTieringTestAccounts
                        Description       = "Test Account - $appName ($appEnv)"
                        EmployeeID        = "999999"
                        OtherAttributes   = @{ employeeType = "TestAccount" }
                    }

                    New-ADUser @tstParams | Out-Null

                    Write-Host "          + app test account created: $tstSam"
                }
                catch {
                    Write-Host "          - test account could not be created: $tstSam" -ForegroundColor Red 
                    if ($continueOnError -eq $false) {
                        Write-Host "          - continue on error set to false, exiting" -ForegroundColor Red                    
                        Exit         
                    }
                }
            }
            else {
                Write-Host "          + test account already exists: $tstSam"
            }

            #create servers
            Write-Host "        + creating servers"

            $serverCount = (Get-Random -Minimum 1 -Maximum 5) * $envSizeFactor

            for ($i = 1; $i -le $serverCount; $i++) {
                $suffix = "{0:D3}" -f $i
                $computerName = "$appCode$appEnv$suffix"
                $computerDNS = "$computerName.$domainSuffix"

                #pick a os
                if ($appCode -eq "LNX") {
                    $osVersion = Get-Random -InputObject $osVersionsLinux
                }
                else {
                    $osVersion = Get-Random -InputObject $osVersionsWindows
                }

                try {
                    $computerExists = Get-ADComputer $computerName 
                }
                catch {
                    $computerExists = $null
                }

                if ($null -eq $computerExists) {
                    try {
                        New-ADComputer -Name $computerName -SAMAccountName $computerName -DNSHostName $computerDNS -Path $ouAppPath -OperatingSystem $osVersion -Description "$appName $appEnvserver"                                                         

                        #add computer to $serverGroup
                        $serverGroup = "$appName-$appEnv-Servers"
                
                        #sleep error
                        Start-Sleep -Milliseconds 500

                        Write-Host "          + created server: $computerName"
                    }
                    catch {
                        Write-Host "          - server could not be created: $computerName" -ForegroundColor Red 

                        if ($continueOnError -eq $false) {
                            Write-Host "          - continue on error set to false, exiting" -ForegroundColor Red                    
                            Exit         
                        }
                    }

                    try {
                        Add-ADGroupMember -Identity $serverGroup -Members "$computerName$"  
                    }
                    catch {
                        Write-Host "            - server could not be added to server group" -ForegroundColor Red
                    }
                }
                else {
                    Write-Host "          + server already exists: $computerName"
                }
            } 


            #create gpo
            $gpoName = "Servers - $appNAme - $appEnv"
            Write-Host "        + creating gpo"

            try {
                $appGPO = Get-GPO -Name $gpoName -ErrorAction SilentlyContinue 
            }
            catch {
                $appGPO = $null
            }

            if ($null -eq $appGPO) {
                try {
                    $appGPO = New-GPO -Name $gpoName -Comment "$appName $appEnv policy" -ErrorAction SilentlyContinue
                    Write-Host "          + gpo created: $gpoName"
                }
                catch {
                    Write-Host "          - app gpo could not be created: $gpoName" -ForegroundColor Red
                }
            }
            else {
                Write-Host "          + gpo already exists: $gpoName"
            }

            #link GPO to the application OU
            try {
                New-GPLink -Name $gpoName -Target $ouAppPath -Enforced Yes  | Out-Null
                Write-Host "          + gpo linked to OU"
            }
            catch {
                Write-Host "          - gpo could not be linked to app ou" -ForegroundColor Red
            }

            try {
                $serverGroup = $appGroup.Name
                # Set security filtering to only the $serverGroup
                #$groupDN = (Get-ADGroup -Identity $serverGroup).DistinguishedName
                Set-GPPermissions -Name $gpoName -TargetName $serverGroup -TargetType Group -PermissionLevel GpoApply | Out-Null
                #Set-GPPermission -Name $gpoName -TargetName "Authenticated Users" -TargetType Group -PermissionLevel None -Confirm:$false
                Set-GPPermission -Name $gpoName -TargetName "Authenticated Users" -TargetType Group -PermissionLevel GpoRead | Out-Null
            }
            catch {
                Write-Host "          - gpo security filtering could not be set(it's empty anyway)" -ForegroundColor Yello
            }
        }
    }
}

Function Confirm-GMSAs {

    #loop through each gMSA account and create it
    foreach ($gmsaAccount in $gmsaAccounts) {

        $gmsaName = $gmsaAccount.ID
        $groupName = $gmsaAccount.GROUP
        $description = $gmsaAccount.DESCRIPTION
        $gmsaDNSHostName = "$gmsaName.$domainSuffix"

        Write-Host "    + creating and verifying: $gmsaName - $description"
        
        $groupCheck = 

        #check if group exists, if not, create it
        if (-not (Get-ADGroup -Filter { Name -eq $groupName } )) {
            try {
                New-ADGroup -Name $groupName -SamAccountName $groupName -GroupScope Global -GroupCategory Security -Description "password group for $gmsaName" -Path $ouGMSATierGroup | Out-Null
                Write-Host "      + create password group: $groupName"
            }
            catch {
                Write-Host "      - could not create group: $groupName"
                
                if ($continueOnError -eq $false) {
                    Write-Host "  - continue on error set to false, exiting" -ForegroundColor Red                    
                    Exit
                }
            }
        }
        else {
            Write-Host "      + password group already exists: $groupName already"
        }

        $gmsaGroup = Get-ADGroup -Filter { Name -eq $groupName } 

        #check if gMSA exists, if not, create it
        if ($null -eq (Get-ADServiceAccount -Filter { Name -eq $gmsaName } )) {
            New-ADServiceAccount -Name $gmsaName -DNSHostName "$gmsaDNSHostName" -PrincipalsAllowedToRetrieveManagedPassword $gmsaGroup.DistinguishedName -Description $description -Path $ouGMSA | Out-Null

            Write-Host "      + created gMSA"
        }
        else {
            Write-Host "      + gMSA already exists"
        }

        switch ($gmsaAccount.Permission) {
            "createuseraccounts" { 

                if (Set-CreateDeleteUserObjectRights -objectName $gmsaName -targetOU $ouEmployees -objectType gmsa) {
                    Write-Host "        + delegated create user rights"
                    Write-Host "        + on: $ouEmployees"
                }
                else {
                    Write-Host "        - could not delegate user creation rights" -ForegroundColor Red
                    Write-Host "        - on: $ouEmployees" -ForegroundColor Red
                }

                if (Set-CreateDeleteUserObjectRights -objectName $gmsaName -targetOU $ouNewUsers -objectType gmsa) {
                    Write-Host "        + delegated create user rights"
                    Write-Host "        + on: $ouNewUsers"
                }
                else {
                    Write-Host "        - could not delegate user creation rights" -ForegroundColor Red
                }
            }
            "replicate" {
                if (Set-DCSyncRights -objectName $gmsaName  -objectType gmsa) {
                    Write-Host "        + delegated DCSync Rights"
                }
                else {
                    Write-Host "        - could not delegate DCSync rights" -ForegroundColor Red
                }
            }
            "password" {
                if (Set-PasswordResetRights -objectName $gmsaName -targetOU $ouEmployees -objectType gmsa) {
                    Write-Host "        + delegated password reset user rights"
                    Write-Host "        + on: $ouEmployees"
                }
                else {
                    Write-Host "        - could not delegate password reset user rights" -ForegroundColor Red
                    Write-Host "        - on: $ouEmployees" -ForegroundColor Red
                }

                if (Set-PasswordResetRights -objectName $gmsaName -targetOU $ouEmployeesVIP -objectType gmsa) {
                    Write-Host "        + delegated password reset user rights"
                    Write-Host "        + on: $ouEmployeesVIP"
                }
                else {
                    Write-Host "        - could not delegate password reset user rights" -ForegroundColor Red
                    Write-Host "        - on: $ouEmployeesVIP" -ForegroundColor Red
                }
                
                if (Set-PasswordResetRights -objectName $gmsaName -targetOU $ouNewUsers -objectType gmsa) {
                    Write-Host "        + delegated password reset user rights"
                    Write-Host "        + on: $ouNewUsers"
                }
                else {
                    Write-Host "        - could not delegate password reset user rights" -ForegroundColor Red
                    Write-Host "        - on: $ouNewUsers" -ForegroundColor Red
                }           
            }
            "privpassword" {
                if (Set-PasswordResetRights -objectName $gmsaName -targetOU $baseOUAdmin -objectType gmsa) {
                    Write-Host "        + delegated password reset user rights"
                    Write-Host "        + on: $baseOUAdmin"
                }
                else {
                    Write-Host "        - could not delegate password reset rights" -ForegroundColor Red
                }
            }
        }
    }
}

Function Confirm-GroupPolicyFilterGroups {
   

    foreach ($gpfg in $GroupPolicyFilterGroups) {
        
        $groupCheck = $null

        try {
            $groupCheck = Get-ADGroup -Identity $gpfg.GroupName 
        }
        catch {
            $groupCheck = $null
        }

        if ($null -eq $groupCheck) {
            try {
                New-ADGroup -Name $gpfg.GroupName -Description $gpfg.Description -GroupCategory Security -GroupScope DomainLocal -Path $ouGroupPolicyFilterGroup | Out-Null #-WhatIf |
                
                Write-Host "  + group policy filter group created: $($gpfg.GroupName)"
            }
            catch {
                Write-Host "  - group policy filter group could not be created: $($gpfg.GroupName)" -ForegroundColor Red

                if ($continueOnError -eq $false) {
                    Write-Host "  - continue on error set to false, exiting" -ForegroundColor Red                    
                    Exit
                }
            }
        }
        elseif ($null -ne $groupCheck) {
            Write-Host "  + group policy filter group already exists: $($gpfg.GroupName)"
        }
    }
}

Function Confirm-KDSRootKey {
    try {
        $kdsRootKey = Get-KdsRootKey 
    }
    catch {
        $kdsRootKey = $null

    }

    if ($kdsRootKey) {
        Write-Host "   + a KDS root key already exists"
    }
    else {
        Write-Host "   + KDS root key not found"
    
        try {
            #create a new KDS Root Key with a start time of now
            Add-KdsRootKey -EffectiveTime (Get-Date).AddHours(-10)  | Out-Null
            Write-Host "    + KDS root key created successfully"
        }
        catch {
            Write-Host "    + KDS root key could not be created"
        }
    }
}

Function Confirm-NewComputerUserOU {
    $wkoCurrent = (Get-ADObject -Identity $domainDN -Properties wellKnownObjects).wellKnownObjects

    #define the GUIDs for the containers you need to update
    $wkoComputerGUID = "AA312825768811D1ADED00C04FD8D5CD"
    $wkoUsersGUID = "A9D1CA15768811D1ADED00C04FD8D5CD"

    $updatedWKO = @{}

    foreach ($wko in $wkoCurrent) {
        if ($wko -match "^B:32:([A-F0-9]{32}):(.+)$") {
            $guid = $matches[1]
            #$dn = $matches[2]

            #check for GUID and update it with the new OU
            if ($guid -eq $wkoUsersGUID) {
                $originalUsersWKO = $wko
                $updatedUsersWKO = "B:32:$($wkoUsersGUID):$ouNewUsers"
                $updatedWKO[$originalUsersWKO] = $updatedUsersWKO
            }
            elseif ($guid -eq $wkoComputerGUID) {
                $originalComputersWKO = $wko
                $updatedComputersWKO = "B:32:$($wkoComputerGUID):$ouNewComputers"
                $updatedWKO[$originalComputersWKO] = $updatedComputersWKO
            }
        }
    }

    #apply the updated Well-Known Objects back to Active Directory
    try {
        if ($updatedWKO.Count -gt 0) {
            foreach ($original in $updatedWKO.Keys) {
                $newValue = $updatedWKO[$original]
                Set-ADObject -Identity $domainDN -Remove @{wellKnownObjects = $original } -Add @{wellKnownObjects = $newValue } | Out-Null
            }

            Write-Host "  + updated location for new computer and user objects"
        }
        else {
            Write-Host "  + no updates were required for new computer and user objects"
        }
    }
    catch {
        Write-Host "  - location for new computer and user objects could not be updated" -ForegroundColor Red
    }   
}

Function Confirm-PasswordPolicyGroups {
    foreach ($ppg in $passwordpolicyGroups) {

        $groupCheck = $null

        try {
            $groupCheck = Get-ADGroup -Identity $ppg.GroupName 
        }
        catch {
            $groupCheck = $null
        }

        if ($null -eq $groupCheck) {
            try {
                New-ADGroup -Name $ppg.GroupName -Description $ppg.Description -GroupCategory Security -GroupScope Global -Path $ouPasswordPolicyGroup
                
                Write-Host "  + password policy group created: $($ppg.GroupName)" #-ForegroundColor Green
            }
            catch {
                Write-Host "  - password policy group could not be created: $($ppg.GroupName)" -ForegroundColor Red

                if ($continueOnError -eq $false) {
                    Write-Host "  - continue on error set to false, exiting" -ForegroundColor Red                    
                    Exit
                }
            }
        }
        elseif ($null -ne $groupCheck) {
            Write-Host "  + password policy group already exists: $($ppg.GroupName)"
        }
    }
}

Function Confirm-PasswordPolicies {
    foreach ($ppg in $passwordpolicyGroups) {

        $fgppCheck = $null
    
        try {
            $fgppCheck = Get-ADFineGrainedPasswordPolicy -Identity $ppg.GroupName
        }
        catch {
            $fgppCheck = $null
        }

        if ($null -eq $fgppCheck) {
            try {
                switch ($ppg.GroupName) {
                    FGPP_PrivilegedUsers {
                        $pwdAgeMax = 30
                        $pwdLength = 16
                        $pwdPrecedence = 5
                    }
                    FGPP_Contractors {
                        $pwdAgeMax = 120
                        $pwdLength = 16
                        $pwdPrecedence = 10
                    }
                    FGPP_HighSecurity {
                        $pwdAgeMax = 90
                        $pwdLength = 16
                        $pwdPrecedence = 15
                    }
                    FGPP_ServiceAccounts_Legacy {
                        $pwdAgeMax = 0
                        $pwdLength = 16
                        $pwdPrecedence = 20
                    }
                    FGPP_ServiceAccounts_Default {
                        $pwdAgeMax = 0
                        $pwdLength = 8
                        $pwdPrecedence = 25
                    }
                }

                New-ADFineGrainedPasswordPolicy  -Name "$($ppg.GroupName)" -DisplayName "$($ppg.GroupName)" -ComplexityEnabled $true -MaxPasswordAge $pwdAgeMax -MinPasswordAge 0 -MinPasswordLength $pwdLength -Description "$($ppg.GroupName)" -PasswordHistoryCount 20 -Precedence $pwdPrecedence  | Out-Null
                Add-ADFineGrainedPasswordPolicySubject -Identity $($ppg.GroupName) -Subjects $($ppg.GroupName) | Out-Null

                Write-Host "  + password policy created: $($ppg.GroupName)" #-ForegroundColor Green
            }
            catch {
                Write-Host "  - could not create password policy: $($ppg.GroupName)" -ForegroundColor Red
            }
            
        }
        else {
            Write-Host "  + password policy already exists: $($ppg.GroupName)"
        }
    }
}

Function Confirm-RestrictionGroups {
    foreach ($rg in $RestrictionGroups) {

        $groupCheck = $null

        try {
            $groupCheck = Get-ADGroup -Identity $rg.GroupName 
        }
        catch {
            $groupCheck = $null
        }

        if ($null -eq $groupCheck) {
            try {
                New-ADGroup -Name $rg.GroupName -Description $rg.Description -GroupCategory Security -GroupScope DomainLocal -Path $ouRestrictionGroup | Out-Null #-WhatIf |
                
                Write-Host "  + restriction group created: $($rg.GroupName)"
            }
            catch {
                Write-Host "  - restriction group could not be created: $($rg.GroupName)" -ForegroundColor Red

                if ($continueOnError -eq $false) {
                    Write-Host "  - continue on error set to false, exiting" -ForegroundColor Red                    
                    Exit
                }
            }
        }
        elseif ($null -ne $groupCheck) {
            Write-Host "  + restriction group already exists: $($rg.GroupName)"
        }
    }
}

Function Confirm-RoleGroups {
    foreach ($rog in $RoleGroups.Keys | Sort-Object ) {
        $roleCapabilities = $RoleGroups[$rog]

        $groupCheck = $null

        try {
            $groupCheck = Get-ADGroup -Identity $rog 
        }
        catch {
            $groupCheck = $null
        }

        if ($null -eq $groupCheck) {
            try {
                New-ADGroup -Name $rog  -Description $roleCapabilities.Description -GroupCategory Security -GroupScope Global -Path $ouRoleGroup #-WhatIf #| | Out-Null 
                
                Write-Host "  + role group created: $rog"
            
                $groupCheck = Get-ADGroup -Identity $rog 
            }
            catch {
                Write-Host "  - role group could not be created: $rog" -ForegroundColor Red
                
                if ($continueOnError -eq $false) {
                    Write-Host "  - continue on error set to false, exiting" -ForegroundColor Red                    
                    Exit
                }
            }
        }
        else {
            Write-Host "  + role group already exists: $rog"
        }
    
        if ($null -ne $groupCheck) {

            Write-Host "    + adding capabilities: $rog"
    
            #$roleGroupMembership = Get-ADGroupMember -Identity $rog  # Get group members instead of MemberOf

            foreach ($rogc in $roleCapabilities.MemberOf | Sort-Object) {
                #check if the group membership already exists
                $isMember = Get-ADGroupMember -Identity $rogc | Where-Object { $_.SamAccountName -eq $rog }

                if ($null -eq $isMember) {
                    try {
                        Add-ADGroupMember -Identity $rogc -Members $rog

                        Write-Host "      + role group member added: $($rogc)"
                    }
                    catch {
                        Write-Host "      - failed adding: $($rogc)" -ForegroundColor Red

                        if ($continueOnError -eq $false) {
                            Write-Host "      - continue on error set to false, exiting" -ForegroundColor Red
                            Exit
                        }
                    }
                }
                else {
                    Write-Host "      + already permissioned: $($rogc)"
                }
            }            
        }   
    }
}

Function Confirm-ServiceAccounts {
      
    $ouServiceAccounts = ($tieringOUs | Where-Object { ($_.Tier -eq "Tier0") -and ($_.Code -eq "tierAccountsService") }).DN

    if ($null -eq $ouServiceAccounts) {
        $ouServiceAccounts = "OU=Service,OU=Accounts,OU=Tier0,$baseOUAdmin"
    }
    
    $accountCheck = $false  
    
    foreach ($account in $serviceAccounts) {

        $accountName = $account.Id
        $accountPermission = $account.Permission
        $accountSPN = $account.SPN
        $accountUPN = "$accountName@$domainSuffix"

        try {
            Get-ADUser -Identity $accountName  | Out-Null
            $accountCheck = $true            
        }
        catch {
            $accountCheck = $false
        }     
        

        if ($accountCheck -ne $false) {
            Write-Host "  + service account already exists: $accountName"
        }

        if ($accountCheck -eq $false) {
            try {                     
                New-ADUser -Name $accountName -SamAccountName $accountName -UserPrincipalName $accountUPN -Enabled $True -PasswordNeverExpires $True -ChangePasswordAtLogon $False -Path $ouServiceAccounts -AccountPassword (ConvertTo-SecureString $passwordDefault -AsPlainText -Force) | Out-Null
                                
                Write-Host "  + created service account: $accountName"            

                #Start-Sleep -Seconds 5     
                
                $accountCheck = $true                                                                                       
            }
            catch {
                Write-Host "  - could not create service account: $accountName" -ForegroundColor Red
                if ($continueOnError -eq $false) {
                    Write-Host "  - continue on error set to false, exiting" -ForegroundColor Red                    
                    Exit
                }                    
            }
        } 

        #add SPN
        if ($accountCheck -eq $true) {        
            if ($accountSPN -ne "") {
                if (((Get-ADUser -Identity $accountName -Property ServicePrincipalNames).ServicePrincipalNames) -notcontains $accountSPN) {
                    try {
                        Set-ADUser -Identity $accountName -ServicePrincipalNames @{Add = "$accountSPN" }
                        Write-Host "    + set SPN $accountSPN"
                    }
                    catch {
                        Write-Host "    - could not set SPN $accountSPN" -ForegroundColor Red
                    }
                }  
                else {
                    Write-Host "    + SPN already set $accountSPN"
                }      
            }
        }

        if ($accountCheck -eq $true) {            
            if (($accountPermission -eq "Domain Admins") -or ($accountPermission -eq "Account Operators")) {

                if ((Get-ADGroupMember -Identity $accountPermission).SamAccountName -contains $accountName) {
                    Write-Host "    + already a member of $accountPermission"
                }
                else {
                    try {
                        Add-ADGroupMember -Identity $accountPermission -Members $accountName
                        Write-Host "    + added to $accountPermission"
                    }
                    catch {
                        Write-Host Write-Host "    - could not be added to $accountPermission" -ForegroundColor Red
                        Exit
                    }
                }

            }
            elseif ($accountPermission -eq "DCSync") {                
                if (Set-DCSyncRights -objectName $accountName -objectType user ) {
                    Write-Host "    + DCSync rights set: $accountSID"
                }
                else {
                    Write-Host "    - DCSync rights could not be set"
                }
            }
        }  
    }
}

Function Confirm-SMB1 {
    $smb1 = Get-WindowsOptionalFeature -FeatureName SMB1Protocol -Online 

    if ($smb1.State -eq "Disabled") {
        try {
            Enable-WindowsOptionalFeature -FeatureName SMB1Protocol -Online -NoRestart | Out-Null
            Write-Host "    + SMB1 enabled, this REQUIRES A REBOOT" -ForegroundColor Yellow
        }
        catch {
            Write-Host "    - SBM1 could not be enabled" -ForegroundColor Red
        }
    }
    elseif ($smb1.State -eq "Enabled") {
        Write-Host "    + SMB1 is already enabled"  
    }   
}

Function Confirm-SMBSigning {
    try {
        Set-SmbClientConfiguration -RequireSecuritySignature 0 -EnableSecuritySignature 0 -Confirm -Force | Out-Null
        Write-Host "    + SMB signing disabled"
    }
    catch {
        Write-Host "    - SMB signing disabled could not be disabled" -ForegroundColor Red
    }
}

Function Confirm-TieringOUs {
    foreach ($tou in $tieringOUs) {
        $ouFullPath = "OU=$($tou.Name),$($tou.Path)"

        #first check the baseOU
        $ouCheck = $null
        try {        
            $ouCheck = Get-ADOrganizationalUnit -Identity $ouFullPath -WarningAction SilentlyContinue 
        }
        catch {
            $ouCheck = $null
        }

        if ($null -eq $ouCheck) {                
            try {
                New-ADOrganizationalUnit -Name "$($tou.Name)" -Path $tou.Path -ProtectedFromAccidentalDeletion $false
                Write-Host "  + tier ou created: $ouFullPath"
            }
            catch {
                Write-Host "  - tier ou could not be created: $ouFullPath"
                    
                if ($continueOnError -eq $false) {
                    Write-Host "  - continue on error set to false, exiting" -ForegroundColor Red 
                    Exit
                }
            }        
        }
        else {
            Write-Host "  + tier ou already exists: $ouFullPAth"
        }
    }
}

Function Invoke-DesktopAction {
    param(
        [string]$desktopAction
    )
    $accountDesktop = ($actionAccounts | Where-Object { $_.ID -eq "desktop" }).AccountName
    $desktopCredential = New-Object -TypeName System.Management.Automation.PSCredential -ArgumentList $accountDesktop, $passwordSecure
        
    $desktopAction = $desktopAction

    switch ($desktopAction) {

        #deletes a computer if one exists
        computerDelete {
            $computerToAction = $null
            $computerToAction = Get-ADComputer -Filter * -SearchBase $ouWorkstations
            
            if ($null -ne $computerToAction) {
                if ($computerToAction.count -gt 1) {                
                    $computerToAction = $computerToAction | Get-Random -Count 1
                }

                try {                    
                    Remove-ADComputer -Identity $computerToAction -Confirm:$false -Credential $desktopCredential    

                    if ($showAllActions -eq $True) {
                        Write-Host "      + deleted computer: $($computerToAction.Name)"    
                    }
                }
                catch {
                    #not worth exiting for
                    Write-Host "      - could not delete computer: $($computerToAction.Name)" -ForegroundColor Red
                }
            }
            else {
                Write-Host "      ~ no computers found" -ForegroundColor Yellow
            }
        }
        #disables a computer if one exists
        computerDisable {
            $computerToAction = $null
            $computerToAction = Get-ADComputer -Filter { Enabled -eq $True } -SearchBase $ouWorkstations
            
            if ($null -ne $computerToAction) {
                if ($computerToAction.count -gt 1) { 
                    $computerToAction = $computerToAction | Get-Random -Count 1
                }

                try {
                    Set-ADComputer -Identity $computerToAction -Enabled $False -Credential $desktopCredential     
                    Move-ADObject -Identity $computerToAction -TargetPath $ouWorkstationsExpired -Credential $desktopCredential                

                    if ($showAllActions -eq $True) {
                        Write-Host "      + disabled computer: $($computerToAction.Name)"  
                    }
                }
                catch {
                    #not worth exiting
                    Write-Host "      - could not disable computer: $($computerToAction.Name)" -ForegroundColor Red 
                }
            }
            else {
                Write-Host "      ~ no computers found" -ForegroundColor Yellow
            }
        }
        #creates a new computer of differing types, virtual, laptop, workstation, engineering etc
        computerNew {
            $computerType = @("ENG", "FLD", "KSK", "WKS", "VDI")
            $computerType = $computerType | Get-Random

            $ouWorkstationTarget = $null

            switch ($computerType) {
                ENG {
                    $ouWorkstationTarget = "OU=Engineering,$ouWorkstations"
                }
                FLD {
                    $ouWorkstationTarget = "OU=Field,$ouWorkstations"
                }
                KSK {
                    $ouWorkstationTarget = "OU=Kiosks,$ouWorkstations"
                }
                WKS {
                    $ouWorkstationTarget = $ouWorkstations
                }
                VDI {
                    $ouWorkstationTarget = "OU=VDI,$ouWorkstations"
                }
            }

            $computerString = -join ((65..90) | Get-Random -Count 9 | ForEach-Object { [char]$_ })
            $computerStringNumber = (1..99).ForEach({ '{0:D2}' -f $_ })[(Get-Random -Minimum 0 -Maximum 99)]
            
            $computerName = "$computerType-$computerString$computerStringNumber"
            $computerDNS = "$computerName.$domainSuffix"

            #all will be this very, because lazy and not real anyway
            $computerOS = "Windows 11 Pro"
            $computerOSVersion = "10.0 (22621)"

            try {
                New-ADComputer -Name $computerName -DNSHostName $computerDNS -Description $computerDNS -OperatingSystem $computerOS -OperatingSystemVersion $computerOSVersion -Enabled $true -Path $ouWorkstationTarget -Credential $desktopCredential 
                
                if ($showAllActions -eq $True) {
                    Write-Host "  + created computer: $computerName"  
                }
            }
            catch {
                Write-Host "  - could not create computer: $computerName" -ForegroundColor Red

                if ($continueOnError -eq $false) {
                    Write-Host " - continue on error set to false, exiting" -ForegroundColor Red                    
                    Exit
                }  
            }
        }
        #creates a new user, bypassing the onboarding process, bad 
        userNew {
            $userToAction = $null
            $userToAction = New-RealADUser -Credential $desktopCredential
        }
        userNewDesEncryption {           
            try {
                New-RealADUser -allowDES $true -Credential $desktopCredential 
                Write-Host "      + DES encryption allowed"  
            }
            catch {
                #not worth exiting
                Write-Host "      - could create account with DES encryption enabled" -ForegroundColor Red
            }
        }
        userNewReversibleEncryption {
            try {
                
                New-RealADUser -allowReversionEncryption $true -Credential $desktopCredential             
                Write-Host "      + reversible encryption allowed"  
            }
            catch {
                #not worth exiting
                Write-Host "      - could not create an account with reversible encryption allowed" -ForegroundColor Red
            }
        }   
        userNewPasswordNotRequired {
            try {
                
                New-RealADUser -passNotRequired $true -Credential $desktopCredential             
                Write-Host "      + password not required allowed"  
            }
            catch {
                #not worth exiting
                Write-Host "      - could not create an account with password not required allowed" -ForegroundColor Red
            }
        }                          
        #disables a user - skip VIPs
        userDisable {
            $userToAction = $null
            $userToAction = Get-ADUser -Filter { Enabled -eq $True } -Properties Enabled -SearchBase $ouEmployees -SearchScope OneLevel
            
            if ($null -ne $userToAction) {
                if ($userToAction.count -gt 1) {
                    $userToAction = $userToAction | Get-Random -Count 1
                }

                try {
                    $userToAction | Set-ADUser -Enabled $False -Credential $desktopCredential  
                    Move-ADObject -Identity $userToAction -TargetPath $ouEmployeesExpired -Credential $desktopCredential 
                   
                    if ($showAllActions -eq $True) {
                        Write-Host "    + disabled user: $($userToAction.SamAccountName)"
                    }
                }
                catch {
                    #not worth exiting
                    Write-Host "    + could not disable user: $($userToAction.SamAccountName)" -ForegroundColor Red
                }
            }
            else {
                Write-Host "      ~ no users found" -ForegroundColor Yellow
            }
        }
        #updates a department group, looks up the department for a job title then matches the user to the group
        updateDepartmentGroup {
            $uUser = Get-ADUser -Filter { Enabled -eq $True } -SearchBase $ouEmployees -SearchScope OneLevel -Properties MemberOf, Title, Department | Get-Random -Count 1

            if ($null -ne $uUser) {

                #updated department and job role
                $uDepartment = Get-Random -InputObject ($selectedDepartments | Where-Object { $_.Name -ne "C-Suite" })
                $uDepartmentName = $uDepartment.Name
                $uDepartmentPosition = Get-Random -InputObject $uDepartment.Positions
                $uDepartmentLevel = Get-Random -InputObject $departmentsJobLevels
                $uJobTitle = "$uDepartmentPosition $uDepartmentLevel"
                $deptRoleGroupName = "$uDepartmentName - $uDepartmentPosition"  

                #remove old department

                Write-Host "    + updating department for user: $($uUser.Name) [$($uUser.SamAccountName)]"

                $uUser.MemberOf | ForEach-Object {
                    $group = Get-ADGroup $_ -Properties Name
    
                    if ($group.Name -like "$($uUser.Department)*") {

                        try {
                            Remove-ADGroupMember -Identity $group.Name -Members $uUser -Confirm:$false                
                        }
                        catch {
                            Write-Host "      - could not remove user from existing department group: $($group.Name)" -ForegroundColor Red

                            if ($continueOnError -eq $false) {
                                Write-Host "      - continue on error set to false, exiting" -ForegroundColor Red                    
                                Exit
                            }            
                        }  
                    }
                }

                try {
                    Set-ADUser -Identity $uUser -Title $uJobTitle -Department $uDepartmentName -Description $uJobTitle

                    Write-Host "      + user department updated: $uDepartmentName"     
                    Write-Host "      + user description updated: $uJobTitle"   
                    Write-Host "      + user job title updated: $uJobTitle" 
                }
                catch {
                    Write-Host "      - could not update department and job title" -ForegroundColor Red

                    if ($continueOnError -eq $false) {
                        Write-Host "  - continue on error set to false, exiting" -ForegroundColor Red                    
                        Exit
                    }            
                }  

                try {
                    Add-ADGroupMember -Identity $deptRoleGroupName -Members $uUser   
        
                    Write-Host "      + user added to new department group: $deptRoleGroupName"     
                }
                catch {
                    Write-Host "      - could not add user to new department group: $deptRoleGroupName" -ForegroundColor Red

                    if ($continueOnError -eq $false) {
                        Write-Host "      - continue on error set to false, exiting" -ForegroundColor Red                    
                        Exit
                    }            
                } 

            }
            else {
                Write-Host "      ~ no users found" -ForegroundColor Yellow
            }
        }
    }
}

Function Invoke-DomainAdminAction {
    param(
        [string]$domainAdminAction
    )

    $accountDomainAdmin = ($actionAccounts | Where-Object { $_.ID -eq "domainadmin" }).AccountName
    $domainAdminCredential = New-Object -TypeName System.Management.Automation.PSCredential -ArgumentList $accountDomainAdmin, $passwordSecure
        
    switch ($domainAdminAction) {      
          
        #dnsRecordAdd
        dnsRecordAdd {
            $dnsRecordTypes = @("enterpriseapp", "server", "workstation", "generic")
            $dnsRecordType = $dnsRecordTypes | Get-Random


            $dnsGenericRecords = @("email", "mail", "www", "vpn", "intranet", "sspr", "sharepoint", "hcm", "helpdesk")            

            switch ($dnsRecordType) {
                enterpriseapp {
                    $enterpriseApp = $selectedEnterpriseApps | Get-Random
                    $enterpriseAppEnvironment = $enterpriseAppsEnvironments | Get-Random
                    $dnsRecordToCreate = "$($enterpriseApp.ID)$($enterpriseAppEnvironment)"   
                }
                generic {
                    $dnsRecordToCreate = $dnsGenericRecords | Get-Random            
                }
                server {
                    $computerToCheck = $null
                    $computerToCheck = Get-ADComputer -Filter * -SearchBase $ouServers 
                        
                    if ($null -ne $computerToCheck) {
                        if ($computerToCheck.count -gt 1) { 
                            $computerToCheck = $computerToCheck | Get-Random
                        }   
                    }

                    $dnsRecordToCreate = $computerToCheck.Name
                }
                workstation { 
                    $computerToCheck = $null
                    $computerToCheck = Get-ADComputer -Filter * -SearchBase $ouWorkstations
                        
                    if ($null -ne $computerToCheck) {
                        if ($computerToCheck.count -gt 1) { 
                            $computerToCheck = $computerToCheck | Get-Random
                        }   
                    }

                    $dnsRecordToCreate = $computerToCheck.Name
                }       
            }
            
            $dnsRecordCheck = $null

            try {    
                $dnsRecordCheck = Get-DnsServerResourceRecord -Name $dnsRecordToCreate -ZoneName $domainSuffix -WarningAction SilentlyContinue -ErrorAction SilentlyContinue                    
            }
            catch {
                $dnsRecordCheck = $null
            }

            #create the dns record
            if ($null -eq $dnsRecordCheck) {

                Write-Host "      + creating dns record: $dnsRecordToCreate"

                $result = Invoke-Command -ComputerName localhost -ArgumentList $dnsRecordToCreate, $domainSuffix -Credential $domainAdminCredential -ScriptBlock {

                    $dnsRecordToCreate = $args[0]
                    $domainSuffix = $args[1]

                    $randomIP = "{0}.{1}.{2}.{3}" -f (Get-Random -Minimum 1 -Maximum 254),
                    (Get-Random -Minimum 0 -Maximum 255),
                    (Get-Random -Minimum 0 -Maximum 255),
                    (Get-Random -Minimum 1 -Maximum 254)
 
                    
                    try {           
                        Add-DnsServerResourceRecord -A -Name $dnsRecordToCreate -IPv4Address $randomIP -ZoneName $domainSuffix                                     
                        return $true
                    }
                    catch {
                        return $false
                    }
                }

                if ($result -eq $true) {

                    if ($showAllActions -eq $True) {
                        Write-Host "        + created dns record: $dnsRecordToCreate"
                    }
                }
                elseif ($result -eq $false) {
                    #not worth exiting
                    Write-Host "        - could not create dns record: $dnsRecordToCreate" -ForegroundColor Red
                }
            }
            elseif ($dnsRecordCheck -eq $true) {
                if ($showAllActions -eq $True) {
                    Write-Host "        - dns record already exists: $dnsRecordToCreate"                
                }
            }
        }   
        #dnsRecord delete
        dnsRecordDelete {
            $dnsRecordTypes = @("server", "workstation", "generic")
            $dnsRecordType = $dnsRecordTypes | Get-Random

            $dnsGenericRecords = @("email", "mail", "www", "vpn", "intranet", "sspr", "sharepoint", "hcm", "helpdesk")            

            switch ($dnsRecordType) {
                generic {
                    $dnsRecordToDelete = $dnsGenericRecords | Get-Random
                }
                server {
                    $computerToCheck = $null
                    $computerToCheck = Get-ADComputer -Filter * -SearchBase $ouServers
                        
                    if ($null -ne $computerToCheck) {
                        if ($computerToCheck.count -gt 1) { 
                            $computerToCheck = $computerToCheck | Get-Random
                        }   
                    }

                    $dnsRecordToDelete = $computerToCheck.Name
                }
                workstation { 
                    $computerToCheck = $null
                    $computerToCheck = Get-ADComputer -Filter * -SearchBase $ouWorkstations
                        
                    if ($null -ne $computerToCheck) {
                        if ($computerToCheck.count -gt 1) { 
                            $computerToCheck = $computerToCheck | Get-Random
                        }   
                    }

                    $dnsRecordToDelete = $computerToCheck.Name
                }       
            }
            
            $dnsRecordCheck = $null
            
            try {    
                $dnsRecordCheck = Get-DnsServerResourceRecord -Name $dnsRecordToDelete -ZoneName $domainSuffix -WarningAction SilentlyContinue -ErrorAction SilentlyContinue                  
            }
            catch {
                $dnsRecordCheck = $null
            }
                        
            if ($null -ne $dnsRecordCheck) {
                $result = Invoke-Command -ComputerName localhost -ArgumentList $dnsRecordToDelete, $domainSuffix -Credential $domainAdminCredential -ScriptBlock {
                    
                    $dnsRecordToDelete = $args[0]
                    $domainSuffix = $args[1]                                        
                    
                    try {                        
                        Remove-DnsServerResourceRecord -Name $dnsRecordToDelete -RRType A -ZoneName $domainSuffix -Confirm:$false -Force
                        return $true
                    }
                    catch {
                        return $false
                    }
                }

                if ($result -eq $true) {
                    if ($showAllActions -eq $true) {
                        Write-Host "  + deleted dns record: $dnsRecordToDelete"
                    }
                }
                elseif ($result -eq $false) {                    
                    Write-Host "      - could not delete dns record: $dnsRecordToDelete" -ForegroundColor Red
                }
            }
            else {
                Write-Host "      - dns record already deleted: $dnsRecordToDelete" -ForegroundColor Red
            }
        }               
        #gpo link
        gpoLink {
            $ouServers = "OU=servers,$domainBaseLocation"      

            $gpoAll = Get-GPO -All

            $gposToLink = @("Servers - ALL - Windows Update", "Servers - ALL - Temporary", "Servers - ALL - Legacy", "Servers - ALL - Blank")
            $gpoToLink = $gposToLink | Get-Random


            $gpoServer = $gpoAll | Where-Object { ($_.DisplayName -like "$gpoToLink") } 

            $gpoServerNL = $gpoServer | Where-Object {
                $_ | Get-GPOReport -ReportType XML | Select-String -NotMatch "<LinksTo>"
            }

            
            if ($null -ne $gpoServerNL) {
            
                $gpoServerNL = ($gpoServerNL | Get-Random).DisplayName

                $result = @()
                
                $result = Invoke-Command -ComputerName localhost -Credential $domainAdminCredential -ArgumentList $ouServers, $gpoServerNL -ScriptBlock {
                    $ouServers = $args[0]
                    $gpoServerNL = $args[1]

                    try {
                        New-GPLink -Name $gpoServerNL -Target $ouServers -LinkEnabled Yes -Enforced No | Out-Null
                        Return $True
                    }
                    catch {
                        Return $False
                    }
                }
                
                if ($result -eq $True) {
                    if ($showAllActions -eq $True) {
                        Write-Host "      + linked gpo: $gpoServerNL to $ouServers"
                    }
                }
                elseif ($result -eq $False) {
                    Write-Host "      - could not link gpo: $gpoServerNL to $ouServers" -ForegroundColor Red
                }
            }
            
        }         
        #gponew
        gpoNew {            
            $gposToCreate = @("Servers - ALL - Windows Update", "Servers - ALL - Temporary", "Servers - ALL - Legacy", "Servers - ALL - Blank")
            
            $gpoNAme = $gposToCreate

            foreach ($gpoName in $gposToCreate) {
            
                $gpoCheck = $null

                try {
                    $gpoCheck = Get-GPO -Name $gpoName -ErrorAction SilentlyContinue
                }
                catch {
                    $gpoCheck = $null
                }
              
                if ($null -eq $gpoCheck) {    
                    $result = $null
                    $result = Invoke-Command -ComputerName localhost -ArgumentList $gpoName -Credential $domainAdminCredential -ScriptBlock {
                        try {
                            $gpoName = $args[0]
                            New-GPO -Name $gpoName -Comment $gpoName | Out-Null       
                            Return $True
                        }
                        catch {
                            Return $False
                        }         
                            
                        if ($result -eq $True) {
                            if ($showAllActions -eq $True) {
                                Write-Host "      + created gpo: $gpoName (or already exists)"  
                            }
                        }
                        elseif ($result -eq $False) {
                            Write-Host "      - could not create gpo: $gpoName" -ForegroundColor Red
                        }                                         
                    }                            
                }   
                else {
                    Write-Host "      + created gpo: $gpoName (already exists)" 
                } 
            }
        }    
        #gpo link remove
        gpoLinkRemove {
            $gposLinked = $null
            $gposLinked = (Get-GPInheritance -Target $ouServers).GpoLinks | Where-Object { $_.DisplayName -like "Servers - ALL - Temporary" }            

            if ($null -ne $gposLinked) {
                if ($gposLinked.Count -gt 1) {
                    $gpoServerLinked = ($gposLinked | Get-Random).DisplayName
                }
                else {
                    $gpoServerLinked = ($gposLinked | Get-Random).DisplayName
                }
                              
                $result = $null
                $result = Invoke-Command -ComputerName localhost -Credential $domainAdminCredential -ArgumentList $ouServers, $gpoServerLinked -ScriptBlock {
                    $ouServers = $args[0]
                    $gpoServerLinked = $args[1]

                    try {
                        Remove-GPLink -Name $gpoServerLinked -Target $ouServers | Out-Null
                        Return $True
                    }                        
                    catch {
                        Return $False
                    }
                }
                if ($result -eq $True) {
                    if ($showAllActions -eq $true) {
                        Write-Host "      + removed gpo link: $gpoServerLinked on $ouServers"
                    }
                }
                elseif ($result -eq $False) {                
                    Write-Host "      - could not remove gpo link: $gpoServerLinked on $ouServers" -ForegroundColor Red
                }                
            }
        }                                  
        #newSubnet{        
        newSubnet {
            try {
                $randomIP = "{0}.{1}.{2}.{3}" -f (Get-Random -Minimum 1 -Maximum 254),
                (Get-Random -Minimum 0 -Maximum 255),
                (Get-Random -Minimum 0 -Maximum 255),
                (Get-Random -Minimum 1 -Maximum 254)

                $randomIpNetmask = $randomIP -replace "\d{1,3}$", "0/24"
                
                $randomIpNetmaskLocation = "Subnet: $randomIpNetmask"

                New-ADReplicationSubnet -Name $randomIpNetmask -Location $randomIpNetmaskLocation -Credential $domainAdminCredential
                
                if ($showAllActions -eq $true) {
                    Write-Host "      + created subnet: $randomIPNetMask"
                }
            }
            catch {
                Write-Host "      - could not create subnet: $randomIPNetMask" -ForegroundColor Red
            }
        }
        #setSPN for computer server
        setServerSPN {
            $computerToAction = $null          
            $computerToAction = Get-ADComputer -Filter * -Properties Description -SearchBase $ouServers

            $servicePrincipalName = $null    
            $servicePrincipalName = $servicePrincipalNames | Get-Random
            
            if ($null -ne $computerToAction) {
                if ($computerToAction.count -gt 1) { 
                    $computerToAction = $computerToAction | Get-Random
                }   
                try {
                    $servicePrincipalName = $servicePrincipalName + '/' + $computerToAction.DNSHostName
                    Set-ADComputer -Identity $computerToAction -ServicePrincipalNames @{Add = "$servicePrincipalName" } -Credential $domainAdminCredential
                    
                    Write-Host "      + set SPN: $servicePrincipalName on $($computerToAction.Name)"                    
                }
                catch {
                    Write-Host "      - could not set SPN: $servicePrincipalName on $($computerToAction.Name)" -ForegroundColor Red
                }
            }
        }                
    }
}

Function Invoke-HelpdeskAction {
    param(
        [string]$helpdeskAction
    )

    $accountHelpdesk = ($actionAccounts | Where-Object { $_.ID -eq "helpdesk" }).AccountName
    $helpdeskCredential = New-Object -TypeName System.Management.Automation.PSCredential -ArgumentList $accountHelpdesk, $passwordSecure

    switch ($helpdeskAction) {
        #disable a user
        userDisable {
            $userToAction = $null
            $userToAction = Get-ADUser -Filter { Enabled -eq $True } -Properties Enabled -SearchBase $ouEmployees -SearchScope OneLevel
            
            if ($null -ne $userToAction) {
                if ($userToAction.count -gt 1) {
                    $userToAction = $userToAction | Get-Random
                }
                                
                try {
                    Set-ADUser -Identity $userToAction -Enabled $False -Credential $helpdeskCredential 
                    
                    if ($showAllActions -eq $True) {    
                        Write-Host "      + disabled user: $($userToAction.SamAccountName)"       
                    }
                }
                catch {
                    #not worth exiting
                    Write-Host "      - could not disable user: $($userToAction.SamAccountName)" -ForegroundColor Red  
                }
            }
            else {
                Write-Host "      ~ no users found" -ForegroundColor Yellow
            }
        }
        #enable a user
        userEnable {
            $userToAction = $null
            $userToAction = Get-ADUser -Filter { Enabled -eq $False } -Properties Enabled -SearchBase $ouEmployees -SearchScope OneLevel
            
            if ($null -ne $userToAction) {
                if ($userToAction.count -gt 1) {
                    $userToAction = $userToAction | Get-Random
                }
                try {
                    Set-ADUser -identity $userToAction -Enabled $True -Credential $helpdeskCredential      
                    
                    if ($showAllActions -eq $True) {
                        Write-Host "      + enabled user: $($userToAction.SamAccountName)"  
                    }
                }
                catch {
                    #not worth exiting
                    Write-Host "      - could not enable user: $($userToAction.SamAccountName)" -ForegroundColor Red 
                }
            }
            else {
                Write-Host "      ~ no users found" -ForegroundColor Yellow
            }
        }
        #disable computer
        computerDisable {
            $computerToAction = $null
            $computerToAction = Get-ADComputer -Filter { Enabled -eq $True } -SearchBase $ouWorkstations
            
            if ($null -ne $computerToAction) {
                if ($computerToAction.count -gt 1) { 
                    $computerToAction = $computerToAction | Get-Random
                }

                try {
                    Set-ADComputer -Identity $computerToAction -Enabled $False -Credential $helpdeskCredential 

                    if ($showAllActions -eq $True) {
                        Write-Host "      + disabled computer: $($computerToAction.Name)"  
                    }
                }
                catch {
                    #not worth exiting
                    Write-Host "      - could not disable computer: $($computerToAction.Name)" -ForegroundColor Red 
                }
            }
            else {
                Write-Host "      ~ no computers found" -ForegroundColor Yellow
            }
        }
        #enable a computer
        computerEnable {       
            $computerToAction = $null    
            $computerToAction = Get-ADComputer -Filter { Enabled -eq $False } -SearchBase $ouWorkstations

            if ($null -ne $computerToAction) {                
                if ($computerToAction.count -gt 1) { 
                    $computerToAction = $computerToAction | Get-Random
                }

                try {
                    Set-ADComputer -Identity $computerToAction -Enabled $True -Credential $helpdeskCredential 

                    if ($showAllActions -eq $True) {
                        Write-Host "      + enabled computer: $($computerToAction.Name)"  
                    }
                }
                catch {
                    #not worth exiting
                    Write-Host "      - could not enable computer: $($computerToAction.Name)" -ForegroundColor Red 
                }
            }
            else {
                Write-Host "      ~ no computers found" -ForegroundColor Yellow
            }
        }
        #abnormal password reset with 30 second delay
        passwordAbnormalRefresh {
            $userToAction = $null
            $userToAction = Get-ADUser -Filter { Enabled -eq $True } -Properties Enabled -SearchBase $ouEmployees -SearchScope OneLevel

            if ($null -ne $userToAction) {
                if ($userToAction.count -gt 1) { 
                    $userToAction = $userToAction | Get-Random
                }                
                
                try {
                    $userToAction | Set-ADUser -ChangePasswordAtLogon $True -Credential $helpdeskCredential     
                    
                    Start-Sleep -Seconds 10

                    $userToAction | Set-ADUser -ChangePasswordAtLogon $False -Credential $helpdeskCredential    
                     
                    Write-Host "      + abnormaly refreshed password: $($userToAction.SamAccountName)"                                   
                }
                catch {
                    #not worth exiting
                    Write-Host "      - could not abnormaly refresh password: $($userToAction.SamAccountName)" -ForegroundColor Red    
                }
            }
            else {
                Write-Host "      ~ no users found" -ForegroundColor Yellow
            }
        }        
        #set password at next logon
        passwordAtNextLogon {
            $userToAction = $null
            $userToAction = Get-ADUser -Filter { Enabled -eq $True } -Properties Enabled -SearchBase $ouEmployees -SearchScope OneLevel

            if ($null -ne $userToAction) {
                if ($userToAction.count -gt 1) { 
                    $userToAction = $userToAction | Get-Random
                }                
                
                try {
                    $userToAction | Set-ADUser -ChangePasswordAtLogon $True -Credential $helpdeskCredential     
                    
                    if ($showAllActions -eq $True) { 
                        Write-Host "      + change password at next logon set: $($userToAction.SamAccountName)"               
                    }
                }
                catch {
                    #not worth exiting
                    Write-Host "      - could not set change password at next logon: $($userToAction.SamAccountName)" -ForegroundColor Red    
                }
            }
            else {
                Write-Host "      ~ no users found" -ForegroundColor Yellow
            }
        }
        #reset password
        passwordReset {
            $userToAction = $null
            $userToAction = Get-ADUser -Filter { Enabled -eq $True } -Properties Enabled -SearchBase $ouEmployees -SearchScope OneLevel
            $userPassword = New-ComplexPassword -passwordLength 14

            if ($null -ne $userToAction) {                
                if ($userToAction.count -gt 1) { 
                    $userToAction = $userToAction | Get-Random
                }              

                try {
                    Set-ADAccountPassword -Identity $userToAction -Reset -NewPassword (ConvertTo-SecureString -AsPlainText "$userPassword" -Force) -Credential $helpdeskCredential  
                    
                    if ($showAllActions -eq $True) { 
                        Write-Host "      + changed password: $($userToAction.SamAccountName)"        
                    }
                }
                catch {
                    #not worth exiting
                    Write-Host "      - could not change password: $($userToAction.SamAccountName)" -ForegroundColor Red   
                }
            }
            else {
                Write-Host "      ~ no users found" -ForegroundColor Yellow
            }
        }     
        #reset password
        passwordResetInDescription {
            $userToAction = $null
            $userToAction = Get-ADUser -Filter { Enabled -eq $True } -Properties Enabled -SearchBase $ouEmployees -SearchScope OneLevel
            $userPassword = New-ComplexPassword -passwordLength 14

            if ($null -ne $userToAction) {                

                if ($userToAction.count -gt 1) { 
                    $userToAction = $userToAction | Get-Random
                }              

                try {
                    Set-ADAccountPassword -Identity $userToAction -Reset -NewPassword (ConvertTo-SecureString -AsPlainText "$userPassword" -Force) -Credential $helpdeskCredential  
                    Set-ADUser -Identity $userToAction -Description "Password: $userPassword" -Credential $helpdeskCredential  

                    if ($showAllActions -eq $True) {
                        Write-Host "      + changed password and updated user description: $($userToAction.SamAccountName)"        
                    }
                }
                catch {
                    #not worth exiting
                    Write-Host "      - could not set password in description: $($userToAction.SamAccountName)" -ForegroundColor Red                     
                }
            }
            else {
                Write-Host "      ~ no users found" -ForegroundColor Yellow
            }
        }   
        #update description
        userUpdateDescription {
            $userToAction = $null          
            $userToAction = Get-ADUser -Filter { Description -like "*" } -Properties Description -SearchBase $ouEmployees -SearchScope OneLevel
            
            if ($null -ne $userToAction) {
                if ($userToAction.count -gt 1) { 
                    $userToAction = $userToAction | Get-Random
                }   
                try {
                    $userToActionDescription = $userToAction.Description + ' I'
                    $userToAction | Set-ADUser -Description $userToActionDescription -Credential $helpdeskCredential   

                    if ($showAllActions -eq $True) {
                        Write-Host "      + changed description: $($userToAction.SamAccountName)"             
                    }
                }
                catch {
                    #not worth exiting
                    Write-Host "      - could not change description: $($userToAction.SamAccountName)" -ForegroundColor Red
                }
            }
            else {
                Write-Host "      ~ no users found" -ForegroundColor Yellow
            }
        }        
    }
}

Function Invoke-ServerAction {
    param(
        [string]$serverAction
    )

    $accountServer = ($actionAccounts | Where-Object { $_.ID -eq "server" }).AccountName
    $serverCredential = New-Object -TypeName System.Management.Automation.PSCredential -ArgumentList $accountServer, $passwordSecure

    switch ($serverAction) {
        #delete computer/server
        computerDelete {
            $computerToAction = $null
            $computerToAction = Get-ADComputer -Filter * -SearchBase $ouServers
            
            if ($null -ne $computerToAction) {

                if ($computerToAction.Count -gt 1) {
                    $computerToAction = $computerToAction[(Get-Random -Minimum 0 -Maximum $computerToAction.Count)]
                }

                try {
                    Remove-ADComputer -Identity $computerToAction -Confirm:$False -Credential $serverCredential      
                    
                    if ($showAllActions -eq $True) {               
                        Write-Host "      + server deleted: $($computerToAction.Name)"
                    }
                }
                catch {
                    #not worth exiting
                    Write-Host "      - could not delete server: $($computerToAction.Name)" -ForegroundColor Red
                }
            } 
            else {
                Write-Host "      ~ no servers found" -ForegroundColor Yellow
            }
        }
        #disable computer
        computerDisable {        
            $computerToAction = $null
            $computerToAction = Get-ADComputer -Filter { Enabled -eq $True } -SearchBase $ouServers
            
            if ($null -ne $computerToAction) {

                if ($computerToAction.Count -gt 1) {
                    $computerToAction = $computerToAction[(Get-Random -Minimum 0 -Maximum $computerToAction.Count)]
                }

                try {
                    Set-ADComputer -Identity $computerToAction -Enabled $False -Credential $serverCredential 

                    if ($showAllActions -eq $True) { 
                        Write-Host "      + server disabled: $($computerToAction.Name)"  
                    }
                }
                catch {
                    #not worth exiting
                    Write-Host "      - could not disable server: $($computerToAction.Name)" -ForegroundColor Red
                }
            }
            else {
                Write-Host "      ~ no servers found" -ForegroundColor Yellow
            }      
        }
        #enable computer
        computerEnable {        
            $computerToAction = $null
            $computerToAction = Get-ADComputer -Filter { Enabled -eq $False } -SearchBase $ouServers
            
            if ($null -ne $computerToAction) {

                if ($computerToAction.Count -gt 1) {
                    $computerToAction = $computerToAction[(Get-Random -Minimum 0 -Maximum $computerToAction.Count)]
                }

                try {
                    Set-ADComputer -Identity $computerToAction -Enabled $True -Credential $serverCredential 

                    if ($showAllActions -eq $True) { 
                        Write-Host "      + server enabled: $($computerToAction.Name)"  
                    }
                }
                catch {
                    Write-Host "      - could not enable: $($computerToAction.Name)" -ForegroundColor Red
                }
            } 
            else {
                Write-Host "      ~ no disabled servers found" -ForegroundColor Yellow
            }                 
        }        
        #create a new server, based on enterprise apps
        computerNew {        
            $enterpriseApp = $selectedEnterpriseApps | Get-Random

            $appEnv = $enterpriseAppsEnvironments | Get-Random
            $appName = $enterpriseApp.Name
            $appCode = $enterpriseApp.Id
            $ouAppPath = "OU=$appName,$ouServers"

            $serverGroup = "$appName-$appEnv-Servers"

            if ($appCode -eq "LNX") {
                $osVersion = Get-Random -InputObject $osVersionsLinux
            }
            else {
                $osVersion = Get-Random -InputObject $osVersionsWindows
            }

            $i = 1
            $match = $true

            while ($match) {
                $suffix = "{0:D3}" -f $i
                $computerName = "$appCode$appEnv$suffix"

                try {
                    Get-ADComputer -Identity $computerName | Out-Null
                    $match = $true
                    $i++
                }
                catch {
                    $match = $false   
                }
            }

            $computerDNS = "$computerName.$domainSuffix"
            
            try {
                New-ADComputer -Name $computerName -SAMAccountName $computerName -DNSHostName $computerDNS -Path $ouAppPath -OperatingSystem $osVersion -Description "$appName $appEnvserver"                                                         
                
                $serverGroup = "$appName-$appEnv-Servers"
                
                #sleep error
                Start-Sleep -Milliseconds 500

                Write-Host "          + created server: $computerName"
            }
            catch {
                Write-Host "          - server could not be created: $computerName" -ForegroundColor Red 

                if ($continueOnError -eq $false) {
                    Write-Host "          - continue on error set to false, exiting" -ForegroundColor Red                    
                    Exit         
                }
            }            

            try {
                Add-ADGroupMember -Identity $serverGroup -Members "$computerName$"  
            }
            catch {
                Write-Host "            - server could not be added to server group" -ForegroundColor Red
            }
        }
        #add a member to a group
        groupNewMember {        
            $groupToUpdate = Get-ADGroup -Filter { Name -like "*-Users" } -SearchBase $ouGroups


            if ($null -ne $groupToUpdate) {
                
                $groupToUpdate = $GroupToUpdate | Get-Random 

                $userToAction = $null
                $userToAction = Get-ADUser -Filter * -SearchBase $ouEmployees #-SearchScope OneLevel

                if ($null -ne $userToAction) {
                    if ($userToAction.Count -gt 1) {
                        $userToAction = $userToAction | Get-Random      
                    }
                
                    try {
                        Add-ADGroupMember -Identity $groupToUpdate -Members $userToAction -Credential $serverCredential 

                        if ($showAllActions -eq $True) {
                            Write-Host "      + added user: $($userToAction.SamAccountName) to $($groupToUpdate.Name)"
                        }
                    }
                    catch {
                        #not worth exiting
                        Write-Host "      - could not add:  $($userToAction.SamAccountName) to $($groupToUpdate.Name)" -ForegroundColor Red
                    }
                }
                else {
                    Write-Host "      ~ no users found" -ForegroundColor Yellow
                }                            
            }
            else {
                Write-Host "      ~ no groups found" -ForegroundColor Yellow
            }  
        }
    }
}

Function Invoke-ServiceAccountAction {  
    param(
        [string]$serviceAccount 
    )
   
    $serviceAccountCredential = New-Object -TypeName System.Management.Automation.PSCredential -ArgumentList $serviceAccount, $passwordSecure

    switch ($serviceAccount) {
        #updates the iphone field for users
        svc-callmanager {            
            $userToAction = $null
            $userToAction = Get-ADUser -Filter * -SearchBase $ouEmployees
            
            if ($null -ne $userToAction) {                
                if ($userToAction.count -gt 1) { 
                    $userToAction = $userToAction | Get-Random
                }   

                $userIPPhone = "+" + (Get-Random -Minimum 123456789012 -Maximum 923456789012).ToString('00000')

                try {
                    $userToAction | Set-ADuser -Replace @{ipPhone = $userIPPhone } -Credential $serviceAccountCredential 

                    if ($showAllActions -eq $True) {
                        Write-Host "    + svc-callmanager updated: $($userToAction.SamAccountName)"
                    }
                }
                catch {
                    #not worth exiting
                    Write-Host "    - svc-callmanager could not update: $($userToAction.SamAccountName)" -ForegroundColor Red
                }
            }
            else {
                Write-Host "    - no valid accounts found, skipping" -ForegroundColor Yellow
            }         
    
           
        }                     
        #disables and account
        svc-offboarding {
            $userToAction = $null
            
            $userToAction = Get-ADUser -Filter { Enabled -eq $True } -Properties Enabled -SearchBase $ouEmployees 
           
            if ($null -eq $userToAction) {
                Write-Host "    - no enabled accounts found, skipping" -ForegroundColor Yellow
            } 
            elseif ($null -ne $userToAction) {

                $userToAction = $userToAction | Get-Random

                try {
                    $userToAction | Set-ADUser -Enabled $False -Credential $serviceAccountCredential 
                    Move-ADObject -Identity $userToAction -TargetPath $ouEmployeesExpired
                    
                    if ($showAllActions -eq $True) {
                        Write-Host "    + svc-offboarding disabled: $($userToAction.SamAccountName)"
                    }
                }
                catch {
                    #not worth exiting
                    Write-Host "    - svc-offboarding could not disable: $($userToAction.SamAccountName)" -ForegroundColor Red
                }
            }
        }
        #create an account
        svc-onboarding {
            $userToAction = $null
            $userToAction = New-RealADUser -Credential $serviceAccountCredential           
        }
        svc-pam {
            #select a random department and add the user to that
            $pamGroup = ($confidentialGroups | Get-Random).Name           

            $userToAction = $null
            $userToAction = Get-ADUser -Filter { Enabled -eq $True } -Properties Enabled -SearchBase $ouEmployees
            
            if ($null -ne $userToAction) {                
                if ($userToAction.count -gt 1) { 
                    $userToAction = $userToAction | Get-Random
                }   
            } 
            
            try {
                Add-ADGroupMember -Identity $pamGroup -Members $userToAction -Credential $serviceAccountCredential 

                Write-Host "    + svc-pam added user: $($userToAction.SamAccountName) to $pamGroup"                          
            }
            catch {
                #not worth exiting
                Write-Host "    - svc-pam could not add user: $($userToAction.SamAccountName) to $pamGroup" -ForegroundColor Red          
            }            
        }          
    }
}

Function Move-ObjectsToQuarantine {
    $employees = Get-ADUser -SearchBase $ouEmployees -Filter * -SearchScope OneLevel | Get-Random -Count $maxQuarantine
    if ($null -ne $employees) {
        try {
            foreach ($employee in $employees) {
                $employee | Set-ADUser -Enabled $false
                Move-ADObject -Identity $employee.DistinguishedName -TargetPath $ouEmployeesQuarantined           
            }
            Write-Host "    + employees moved to quarantine" 
        }
        catch {
            Write-Host "    - employees NOT moved to quarantine" -ForegroundColor Red 
        }
    }
    else {
        Write-Host "    - no employees to quarantine" -ForegroundColor Yellow
    }

    <##
    $groups = Get-ADGroup -SearchBase $ouGroups -Filter * | Get-Random -Count $maxQuarantine   
    if($null -ne $groups){
        try{
            foreach ($group in $groups) {
                Move-ADObject -Identity $group.DistinguishedName -TargetPath $ouGroupsQuarantined
            }
            Write-Host "    + groups moved to quarantine" 
        }
        catch{
            Write-Host "    - groups NOT moved to quarantine" -ForegroundColor Red  
        }
    }
        else{
        Write-Host "    - no groups to quarantine" -ForegroundColor Yellow
    }
    ##>

    $servers = Get-ADComputer -SearchBase $ouServers -Filter * | Get-Random -Count $maxQuarantine
    if ($null -ne $servers) {
        try {
            foreach ($server in $servers) {
                $server | Set-ADComputer -Enabled $false
                Move-ADObject -Identity $server.DistinguishedName -TargetPath $ouServersQuarantined
            }
            Write-Host "    + servers moved to quarantine" 
        }
        catch {
            Write-Host "    - servers NOT moved to quarantine"  -ForegroundColor Red 
        }
    }
    else {
        Write-Host "    - no servers to quarantine" -ForegroundColor Yellow
    }

    $workstations = Get-ADComputer -SearchBase $ouWorkstations -Filter * | Get-Random -Count $maxQuarantine
    if ($null -ne $workstations) {
        try {
            foreach ($workstation in $workstations) {
                $workstation | Set-ADComputer -Enabled $false
                Move-ADObject -Identity $workstation.DistinguishedName -TargetPath $ouWorkstationsQuarantined
            }
            Write-Host "    + workstations moved to quarantine" 
        }
        catch {
            Write-Host "    - workstations NOT moved to quarantine"  -ForegroundColor Red 
        }
    }
    else {
        Write-Host "    - no workstations to quarantine" -ForegroundColor Yellow
    }
}

Function New-ComplexPassword {
    Param(
        [parameter(Mandatory = $true)][ValidateRange(0, [int]::MaxValue)][Int]$passwordLength
    ) 

    #password length - 4 (to ensure 1 type of each character)
    #if no password length specified assume 12 characters
    if ($passwordLength -lt 14) {
        #Write-Warning "Password length too short, defaulting to 12 characters"
        $passwordLength = 14
    }

    $passwordLength = $passwordLength - 4
    
    #get a lowercase character
    $charsLower = 97..122 | ForEach-object { [Char] $_ }     
    $cLower = $charsLower[(Get-Random $charsLower.count)]

    #get an uppercase character
    $charsUpper = 65..90 | ForEach-object { [Char] $_ } 
    $cUpper = $charsUpper[(Get-Random $charsUpper.count)]

    #get a number
    $charsNumber = 48..57 | ForEach-object { [Char] $_ } 
    $cNumber = $charsNumber[(Get-Random $charsNumber.count)]

    #get a symbol
    #full list of symbols, some of them Exit password
    #$charsSymbol = 33, 34, 35, 36, 37, 38, 39, 40, 41, 42, 43, 44, 45, 46, 47, 58, 59, 60, 61, 62, 63, 64, 91, 92, 93, 94, 95, 96, 123, 124, 125,126 | ForEach-object { [Char] $_ } 
    $charsSymbol = 35, 36, 40, 41, 42, 44, 45, 46, 47, 58, 59, 63, 64, 92, 95 | ForEach-object { [Char] $_ } 
    $cSymbol = $charsSymbol[(Get-Random $charsSymbol.count)]
    
    #complete the rest of the password
    $ascii = $NULL;
    for ($a = 48; $a -le 122; $a++) {
        $ascii += , [char][byte]$a
    }
   
    for ($loop = 1; $loop -le $passwordLength; $loop++) {
        $thePassword += ($ascii | GET-RANDOM)
    }

    #compile the password and return it
    $thePassword += $cLower + $cUpper + $cNumber + $cSymbol 

    #randomize the string, so it doesn't always end with lower, upper, number, symbol
    $thePassword = ($thePassword -split '' | Sort-Object { Get-Random }) -join ''
   
    $thePassword
}

Function New-GPOAndLinkToDomainAndDCs {
    try {
        $gpoName = "Computers - ALL - UrgentUpdates"

        # Check if the GPO already exists
        $gpo = Get-GPO -Name $gpoName 

        if ($null -eq $gpo) {
            # Create new GPO
            $gpo = New-GPO -Name $gpoName
            Write-Host "      + New GPO created: $gpoName"

            # Set owner to Authenticated Users
            $gpofilter = "(cn={" + $gpo.Id + "})"
            $gpodn = (Get-ADObject -LDAPFilter $gpofilter).DistinguishedName
            $gpopath = "AD:$($gpodn)"
            $acl = Get-Acl -Path $gpopath
            $objUser = New-Object System.Security.Principal.NTAccount("NT AUTHORITY", "Authenticated Users")
            $acl.SetOwner($objUser)
            Set-Acl -Path $gpopath -AclObject $acl
        }
        else {
            Write-Host "      + GPO already exists: $gpoName"
        }

        # Ensure it is linked to the domain
        $domainDN = (Get-ADDomain).DistinguishedName
        $domainLinks = (Get-GPInheritance -Target $domainDN).GpoLinks
        if ($domainLinks.DisplayName -notcontains $gpoName) {
            New-GPLink -Name $gpoName -Target $domainDN -LinkEnabled Yes | Out-Null
            Write-Host "        + Linked GPO to domain"
        }
        else {
            Write-Host "        + GPO already linked to domain"
        }

        # Ensure it is linked to the Domain Controllers OU
        $dcOU = (Get-ADObject -LDAPFilter "(ou=Domain Controllers)").DistinguishedName
        $dcLinks = (Get-GPInheritance -Target $dcOU).GpoLinks
        if ($dcLinks.DisplayName -notcontains $gpoName) {
            New-GPLink -Name $gpoName -Target $dcOU -LinkEnabled Yes | Out-Null
            Write-Host "        + Linked GPO to Domain Controllers OU"
        }
        else {
            Write-Host "        + GPO already linked to Domain Controllers OU"
        }
    }
    catch {
        Write-Host "      - Could not create or link GPO: $($_.Exception.Message)" -ForegroundColor Red
    }
}

Function New-RealADUser {
    param(        
        [System.Management.Automation.PSCredential]$Credential,
        [bool]$allowDES,
        [bool]$allowReversionEncryption,
        [bool]$passNotRequired
    )

    if ($null -ne $usersToCreate) {
        #use random values to create multi thousand unique options!

        $userToCreateBase = ($usersToCreate | Get-Random)

        $uFirstName = Remove-StringLatinCharacters -String $userToCreateBase.name.first
        $uLastName = Remove-StringLatinCharacters -String ($usersToCreate | Get-Random).Name.last

        $ulocation = $userToCreateBase.location
        $uStreet = Remove-StringLatinCharacters -String $ulocation.street.name
        $uStreet = $ulocation.street.number.ToString() + ' ' + $uStreet
                      
        $uPasswordClear = New-ComplexPassword -passwordLength 14
        $uPasswordEncrypted = ConvertTo-SecureString -AsPlainText $uPasswordClear -Force

        do {
            $uEmployeeID = Get-Random -Minimum 500 -Maximum 500000
            
            if ($uEmployeeID.Length -lt 6) {
                $uEmployeeID = $uEmployeeID.ToString().PadLeft(6, "0")
                $SamAccountName = "E$uEmployeeID"          
            }    
        } while (Get-ADUser -Filter { SamAccountName -eq $SamAccountName })

        $uUpnBase = "$uFirstName.$uLastName@$domainSuffix"
        $uUpn = $uUpnBase
        $counter = 1
        $duplicate = $false

        do {
            $existingUser = Get-ADUser -Filter { UserPrincipalName -eq $uUpn }

            if ($existingUser) {
                #found duplicate
                $duplicate = $true
                $uUpn = "$uFirstName.$uLastName$counter@$domainSuffix"
                $counter++
            }
        } while ($existingUser)
   
        #department and job role
        $uDepartment = Get-Random -InputObject ($selectedDepartments | Where-Object { $_.Name -ne "C-Suite" })
        $uDepartmentName = $uDepartment.Name
        $uDepartmentPosition = Get-Random -InputObject $uDepartment.Positions
        $uDepartmentLevel = Get-Random -InputObject $departmentsJobLevels
        $uJobTitle = "$uDepartmentPosition $uDepartmentLevel"
        $deptRoleGroupName = "$uDepartmentName - $uDepartmentPosition"              
        
        $userParameters = $null
        $userParameters = @{
            SamAccountName        = $SamAccountName
            EmployeeID            = $uEmployeeID
            GivenName             = $uFirstName
            Surname               = $uLastName
            City                  = $ulocation.City
            EmailAddress          = $uUpn
            EmployeeNumber        = $uEmployeeID
            UserPrincipalName     = $uUpn
            Enabled               = $True
            ChangePasswordAtLogon = $False
            Department            = $uDepartmentName
            Description           = $uJobTitle
            Title                 = $uJobTitle
            Country               = $userToCreateBase.nat
            StreetAddress         = $uStreet
            PostalCode            = $ulocation.postcode
            Company               = $domainSuffix
            AccountPassword       = $uPasswordEncrypted
            Path                  = $ouEmployees
            Credential            = $Credential
        }

        if ($duplicate -eq $true) {
            #subtract 1 because counter
            $userParameters["Name"] = "$uLastName($($counter-1)), $uFirstName"
            $userParameters["DisplayName"] = "$uLastName($($counter-1)), $uFirstName"
        }
        else {
            $userParameters["Name"] = "$uLastName, $uFirstName"
            $userParameters["DisplayName"] = "$uLastName, $uFirstName"
        }
        
        #only if set
        if ($allowReversionEncryption) { $userParameters["AllowReversiblePasswordEncryption"] = $true }
        if ($passNotRequired) { $userParameters["PasswordNotRequired"] = $true }

        #convert hashtable to PSCustomObject
        $userObject = [PSCustomObject]$userParameters

        try {            
            if ($Credential -and $Credential.UserName) {
                $userObject | New-ADUser  -Credential $Credential
            }
            else {
                $userObject | New-ADUser   
            }

            Start-Sleep -Milliseconds 100

            #if ($showAllActions -eq $True) {
                Write-Host "    + created user account: $SamAccountName"                     
            #}
        }
        catch {
            Write-Host "    - could not create user: $SamAccountName" -ForegroundColor Red

            if ($continueOnError -eq $false) {
                Write-Host "  - continue on error set to false, exiting" -ForegroundColor Red                    
                Exit
            }            
        }             
        
        #add to department group
        try {
            if ($Credential -and $Credential.UserName) {
                Add-ADGroupMember -Identity $deptRoleGroupName -Members $SamAccountName  -Credential $Credential      
                
            }
            else {
                Add-ADGroupMember -Identity $deptRoleGroupName -Members $SamAccountName 
               
            }

            if ($showAllActions -eq $True) {
                Write-Host "      + user added to department role group: $deptRoleGroupName"
            }
        }
        catch {
            Write-Host "      - could not add user to department role group: $deptRoleGroupName" -ForegroundColor Red

            if ($continueOnError -eq $false) {
                Write-Host "  - continue on error set to false, exiting" -ForegroundColor Red                    
                Exit
            }  
        }

        if ($allowDES) {                         
            $newUser = Get-ADUser -Identity $SamAccountName -Properties UserAccountControl
            $CurrentUAC = $newUser.UserAccountControl

            #enforce des
            $NewUAC = $CurrentUAC -bor 0x200000
            
            if ($Credential -and $Credential.UserName) {
                Set-ADUser -Identity $newUser -Replace @{UserAccountControl = $NewUAC } -Credential $Credential
            }
            else {
                Set-ADUser -Identity $newUser -Replace @{UserAccountControl = $NewUAC }
            }
        }

        #set proxy addresses
        try {
            #define primary and secondary SMTP addresses
            $primarySMTP = "SMTP:$uUpn"
            $secondarySMTP = "smtp:$SamAccountName@$domainSuffix"

            $smtpProxies = @($primarySMTP, $secondarySMTP)
          
            if ($Credential -and $Credential.UserName) {
                Set-ADUser -Identity $SamAccountName -Replace @{proxyAddresses = $smtpProxies } -Credential $Credential
            }
            else {
                Set-ADUser -Identity $SamAccountName -Replace @{proxyAddresses = $smtpProxies } 
            }
        }
        catch {
            Write-Host "      - could not set proxy address: $SamAccountName" -ForegroundColor Red
        }
 
    }
    else {
        Write-Host "      - no user object data, exiting" -ForegroundColor Red
        Exit
    }
}

Function New-ServerWithLegacyOS {      
    $osVersion = "Windows Server 2012 R2 Standard"
            
    $enterpriseApp = $selectedEnterpriseApps | Where-Object { $_.ID -ne "LNX" }  | Get-Random

    $appEnv = $enterpriseAppsEnvironments | Get-Random
    $appName = $enterpriseApp.Name
    $appCode = $enterpriseApp.Id
    $ouAppPath = "OU=$appName,$ouServers"

    $serverGroup = "$appName-$appEnv-Servers"

    $i = 1
    $match = $true

    while ($match) {
        $suffix = "{0:D3}" -f $i
        $computerName = "$appCode$appEnv$suffix"

        try {
            Get-ADComputer -Identity $computerName | Out-Null
            $match = $true
            $i++
        }
        catch {
            $match = $false   
        }
    }
            
    $computerDNS = "$computerName.$domainSuffix"

    try {
        New-ADComputer -Name $computerName -SAMAccountName $computerName -DNSHostName $computerDNS -Path $ouAppPath -OperatingSystem $osVersion -Description "$appName $appEnvserver"                                                         
                
        $serverGroup = "$appName-$appEnv-Servers"
                
        #sleep error
        Start-Sleep -Milliseconds 500

        Write-Host "          + created server: $computerName"
    }
    catch {
        Write-Host "          - server could not be created: $computerName" -ForegroundColor Red 

        if ($continueOnError -eq $false) {
            Write-Host "          - continue on error set to false, exiting" -ForegroundColor Red                    
            Exit         
        }
    }            

    try {
        Add-ADGroupMember -Identity $serverGroup -Members "$computerName$"  
    }
    catch {
        Write-Host "            - server could not be added to server group" -ForegroundColor Red
    }
}

Function New-Workstation {
    $computerType = @("ENG", "FLD", "KSK", "WKS", "VDI")
    $computerType = $computerType | Get-Random

    $ouWorkstationTarget = $null

    switch ($computerType) {
        ENG {
            $ouWorkstationTarget = "OU=Engineering,$ouWorkstations"
        }
        FLD {
            $ouWorkstationTarget = "OU=Field,$ouWorkstations"
        }
        KSK {
            $ouWorkstationTarget = "OU=Kiosks,$ouWorkstations"
        }
        WKS {
            $ouWorkstationTarget = $ouWorkstations
        }
        VDI {
            $ouWorkstationTarget = "OU=VDI,$ouWorkstations"
        }
    }

    $computerString = -join ((65..90) | Get-Random -Count 9 | ForEach-Object { [char]$_ })
    $computerStringNumber = (1..99).ForEach({ '{0:D2}' -f $_ })[(Get-Random -Minimum 0 -Maximum 99)]
            
    $computerName = "$computerType-$computerString$computerStringNumber"
    $computerDNS = "$computerName.$domainSuffix"

    #all will be this very, because lazy and not real anyway
    $computerOS = "Windows 11 Pro"
    $computerOSVersion = "10.0 (22621)"

    try {
        New-ADComputer -Name $computerName -DNSHostName $computerDNS -Description $computerDNS -OperatingSystem $computerOS -OperatingSystemVersion $computerOSVersion -Enabled $true -Path $ouWorkstationTarget #-Credential $desktopCredential 
                
        if ($showAllActions -eq $True) {
            Write-Host "    + created computer: $computerName"  
        }
    }
    catch {
        Write-Host "    - could not create computer: $computerName" -ForegroundColor Red

        if ($continueOnError -eq $false) {
            Write-Host "   - continue on error set to false, exiting" -ForegroundColor Red                    
            Exit
        }  
    }
}

Function Remove-StringLatinCharacters {
    #used by the new-realaduser functiom, if there are any weird cyrillic characters returned
    param (
        [string]$String
    )

    [Text.Encoding]::ASCII.GetString([Text.Encoding]::GetEncoding("Cyrillic").GetBytes($String))
}

Function Set-AdminCount {
    try {
        $userToAction = $null
        $userToAction = Get-ADUser -Filter { (Enabled -eq $true) -and (Department -eq "IT") } -SearchBase $ouEmployees -SearchScope OneLevel
        $userToAction = $userToAction | Get-Random

        try {
            if ($null -ne $userToAction) {
                Set-ADUser -Identity $userToAction -Add @{'adminCount' = 1 }                             
                Write-Host "      + adminCount set: $($userToAction.SamAccountName)"               
            }
        }
        catch {
            Write-Host "      - adminCount could not be set: $($userToAction.SamAccountName)" -ForegroundColor Red
        }
    }
    catch {
        #not worth exiting
        Write-Host "      - adminCount could not be set" -ForegroundColor Red
    }
}

Function Set-AdminSDHolderDelegation {
    try {
        $adminSDHolder = Get-ADObject -Identity "CN=AdminSDHolder,CN=SYSTEM,$domainDN" -Properties ntSecurityDescriptor

        #enable inheritence
        $acl = Get-Acl "AD:$($adminSDHolder.DistinguishedName)"
        $acl.SetAccessRuleProtection($false, $false)

        Set-Acl -Path "AD:$($adminSDHolder.DistinguishedName)" -AclObject $acl

        Write-Host "      + inheritance enabled on AdminSDHolder"
    }
    catch {
        Write-Host "      - could not enable inheritance on AdminSDHolder" -ForegroundColor Red
    }
}

Function Set-ASREPRoastingOnAccount {
    try {
        $userToAction = $null
        $userToAction = Get-ADUser -Filter { Enabled -eq $true } -Properties Enabled -SearchBase $ouEmployees -SearchScope OneLevel            
            
        if ($null -ne $userToAction) {

            $userToAction = $userToAction | Get-Random            

            Set-ADAccountControl -Identity $userToAction -DoesNotRequirePreAuth $true
            #Set-ADUser -Identity $userToAction -doe #-Replace @{userAccountControl=4194304}
            
            Write-Host "      + ASREP roasting(DoesNotRequirePreAuth) set on : $($userToAction.samaccountname)"
        }
        else {
            Write-Host "      - could not set ASREP roasting (no accounts found) " -ForegroundColor Red            
        }
    }
    catch {
        Write-Host "      - could not set ASREP roasting on : $($userToAction.SamAccountName)" -ForegroundColor Red
    }
}

Function Set-ConstrainedDelegationToDC {        
    try {
        $computerToAction = Get-ADComputer -Identity $attackBox
    }
    catch {
        Write-Host "      - could not find $attackBox" -ForegroundColor Red  
    }
                
    if ($null -ne $computerToAction) {
        try {
            $domainController = (Get-ADDomainController -Discover | Select-Object -First 1).Hostname

            Set-ADComputer $computerToAction -Add @{'msDS-AllowedToDelegateTo' = @("HOST/$domainController", "ldap/$domainController") } 
            Get-ADComputer $computerToAction | Set-ADAccountControl -TrustedToAuthForDelegation $True
                                                        
            Write-Host "      + configured constrained delegation: $($computerToAction.SamAccountName) -> $domainController"  
        }
        catch {
            Write-Host "      - could not configure constrained delegation: $($computerToAction.SamAccountName) -> $domainController" -ForegroundColor Red  
        }
    }     
}

Function Set-ConstrainedDelegationToDCWithProtrocolTransition {       
    #uses a random workstation as it will over ride the pervious setting 
    try {
        $computerToAction = Get-ADComputer -Filter * -SearchBase $ouServers -SearchScope Subtree | Get-Random
    }
    catch {
        Write-Host "      - could not find a workstation" -ForegroundColor Red  
    }
                
    if ($null -ne $computerToAction) {
        try {
            $domainController = (Get-ADDomainController -Discover | Select-Object -First 1).Hostname

            Set-ADComputer $computerToAction -Add @{'msDS-AllowedToDelegateTo' = @("HOST/$domainController", "ldap/$domainController") } 
            Get-ADComputer $computerToAction | Set-ADAccountControl -TrustedToAuthForDelegation $True
                                                        
            Write-Host "      + configured constrained delegation: $($computerToAction.SamAccountName) -> $domainController"  
        }
        catch {
            Write-Host "      - could not configure constrained delegation: $($computerToAction.SamAccountName) -> $domainController" -ForegroundColor Red  
        }
    }     
}


Function Set-CreateDeleteUserObjectRights {
    param(
        [string]$objectName,
        [string]$targetOU,
        [string]$objectType
    )

    try {
        $adObject = [ADSI]("LDAP://" + $targetOU)

        if ($objectType -eq "user") {
            $objectSID = (Get-ADUser -Identity $objectName).sid
        }
        elseif ($objectType -eq "group") {
            $objectSID = (Get-ADGroup -Identity $objectName).sid
        }
        elseif ($objectType -eq "gmsa") {
            $objectSID = (Get-ADServiceAccount -Identity $objectName).sid
        }
        else {
            return $false
        }

        #user objects
        $userObjectGUID = New-Object Guid "bf967aba-0de6-11d0-a285-00aa003049e2"
        $ACECreateUser = New-Object DirectoryServices.ActiveDirectoryAccessRule($objectSID , 'CreateChild', 'Allow', $userObjectGUID, 'Descendents')         
        $ACEDeleteUser = New-Object DirectoryServices.ActiveDirectoryAccessRule($objectSID , 'DeleteChild', 'Allow', $userObjectGUID, 'Descendents')

        $adObject.psbase.Get_objectsecurity().AddAccessRule($ACECreateUser)
        $adObject.psbase.Get_objectsecurity().AddAccessRule($ACEDeleteUser)
        $adObject.psbase.CommitChanges()

        return $true
    }
    catch {
        return $false
    }
}

Function Set-DCOwner {
    try {
        $userToAction = $null
        $userToAction = Get-ADUser -Filter { (Enabled -eq $true) -and (Department -eq "IT") } -SearchBase $ouEmployees -SearchScope OneLevel
            
        if ($null -ne $userToAction) {            
            $userToAction = $userToAction | Get-Random            

            $objectSID = $userToAction.SID

            $dcTarget = Get-ADDomainController | Select-Object -First 1

            $domainController = [ADSI]("LDAP://" + $($dcTarget.ComputerObjectDN))

            $objectSIDFormat = (New-Object System.Security.Principal.SecurityIdentifier($objectSID)).Value

            $objectSIDIdentifier = [System.Security.Principal.SecurityIdentifier] $objectSIDFormat 

            $objectSIDIdentityRef = [System.Security.Principal.IdentityReference] $objectSIDIdentifier

            $domainController.psbase.objectSecurity.SetOwner($objectSIDIdentityRef)
            $domainController.psbase.commitchanges()

            Write-Host "      + owner set on domain controller: $($dcTarget.HostName)"
            Write-Host "        + owner set to: $($userToAction.samaccountname)"
        }
        else {
            Write-Host "      - could not set owner on domain controller (no accounts found)" -ForegroundColor Red            
        }
    }
    catch {
        Write-Host "      - could not set owner on domain controller" -ForegroundColor Red
    }
}

Function Set-DCSyncRights {
    param(
        [string]$objectName,
        [string]$objectType
    )

    try {
        $adObject = [ADSI]("LDAP://" + $domainDN)
        
        if ($objectType -eq "user") {
            $objectSID = (Get-ADUser -Identity $objectName).sid
        }
        elseif ($objectType -eq "group") {
            $objectSID = (Get-ADGroup -Identity $objectName).sid
        }
        elseif ($objectType -eq "gmsa") {
            $objectSID = (Get-ADServiceAccount -Identity $objectName).sid
        }
        else {
            Write-Host "  - could not set dcsync rights" -ForegroundColor Red
        }

        #DS-Replication-Get-Changes
        $objectGuidGetChanges = New-Object Guid 1131f6aa-9c07-11d1-f79f-00c04fc2dcd2
        $ACEGetChanges = New-Object DirectoryServices.ActiveDirectoryAccessRule($objectSID , 'ExtendedRight', 'Allow', $objectGuidGetChanges)
        $ADObject.psbase.Get_objectsecurity().AddAccessRule($ACEGetChanges)

        #DS-Replication-Get-Changes-All
        $objectGuidGetChanges = New-Object Guid 1131f6ad-9c07-11d1-f79f-00c04fc2dcd2
        $ACEGetChanges = New-Object DirectoryServices.ActiveDirectoryAccessRule($objectSID , 'ExtendedRight', 'Allow', $objectGuidGetChanges)
        $ADObject.psbase.Get_objectsecurity().AddAccessRule($ACEGetChanges)

        #DS-Replication-Get-Changes-In-Filtered-Set
        $objectGuidGetChanges = New-Object Guid 89e95b76-444d-4c62-991a-0facbeda640c
        $ACEGetChanges = New-Object DirectoryServices.ActiveDirectoryAccessRule($objectSID , 'ExtendedRight', 'Allow', $objectGuidGetChanges)
        $ADObject.psbase.Get_objectsecurity().AddAccessRule($ACEGetChanges)
        $ADObject.psbase.CommitChanges()

        return $true
    }
    catch {
        return $false
    }
}

Function Set-DCSyncRightsToIT {
    try {                       
        $userToAction = $null
        $userToAction = Get-ADUser -Filter { (Enabled -eq $true) -and (Department -eq "IT") } -SearchBase $ouEmployees -SearchScope OneLevel
        
        if ($null -ne $userToAction) {
            if ($userToAction.count -gt 1) {
                $userToAction = $userToAction | Get-Random
            }

            if (Set-DCSyncRights -objectType user -objectName $userToAction.SamAccountName) {
                Write-Host "      + DCSync rights granted: $($userToAction.SamAccountName)"
            }
            else {
                Write-Host "      - could not grant DCSync rights: $($userToAction.SamAccountName)" -ForegroundColor Red
            }
        }
        else {
            Write-Host "      - could not set malicious DCSync rights (no accounts found) " -ForegroundColor Red 
        }  
    }
    catch {
        Write-Host "      - could not set malicious DCSync rights" -ForegroundColor Red
    }
}

Function Set-DNSUpdatesToUnsecure {
    try {
        #set dns to nonsecure and secure
        Set-DnsServerPrimaryZone -Name $domainSuffix -DynamicUpdate NonsecureAndSecure
        Write-Host "      + DNS zone set to support nonsecure and secure updates"
    }
    catch {
        Write-Host "      + could not configure DNS zone to support nonsecure and secure updates" -ForegroundColor Red
    }
}

Function Set-DSInstallReplicaRights {
    try {                       

        $adObject = [ADSI]("LDAP://" + $domainDN)

        $userToAction = $null
        $userToAction = Get-ADUser -Filter { (Enabled -eq $true) -and (Department -eq "IT") } -SearchBase $ouEmployees -SearchScope OneLevel
        
        if ($null -ne $userToAction) {
            if ($userToAction.count -gt 1) {
                $userToAction = $userToAction | Get-Random
                $objectSID = $userToAction.SID
            }

            try {
                Write-Host "      + DS-Install-Replica extended right granted: $($userToAction.SamAccountName)"

                #DS-Install-Replica extended right
                $objectGuidGetChanges = New-Object Guid 9923a32a-3607-11d2-b9be-0000f87a36b2
                $ACEGetChanges = New-Object DirectoryServices.ActiveDirectoryAccessRule($objectSID , 'ExtendedRight', 'Allow', $objectGuidGetChanges)
                $ADObject.psbase.Get_objectsecurity().AddAccessRule($ACEGetChanges)
                $ADObject.psbase.CommitChanges()

            }
            catch {
                Write-Host "      - could not grant DS-Install-Replica extended rights: $($userToAction.SamAccountName)" -ForegroundColor Red
            }
        }
        else {
            Write-Host "      - could not grant DS-Install-Replica extended rights (no accounts found) " -ForegroundColor Red 
        }  
    }
    catch {
        Write-Host "      - could not grant DS-Install-Replica extended rights" -ForegroundColor Red
    }
}

Function Set-FGPPGroupToWrongType {
    #only break FGPP_Contractors conver it to universal group
    try {
        $passwordPolicyGroup = Get-ADGroup -Identity FGPP_Contractors

        if ($passwordPolicyGroup.GroupScope -eq "Global") {
            $passwordPolicyGroup | Set-ADGroup -GroupScope Universal

            Write-Host "      + fgpp group converted: $($passwordPolicyGroup.Name)"
        }
        else {
            Write-Host "      + fgpp group already converted: $($passwordPolicyGroup.Name)"
        }
    }
    catch {
        Write-Host "      - fgpp group could not be converted: $($passwordPolicyGroup.Name)" -ForegroundColor Red
    }
}

Function Set-FullControlOnComputer {
    param(
        [string]$adTargetComputer,  
        [string]$adObjectToPermission,
        [string]$objectType
    )

    try {        

        if ($objectType -eq "user") {
            $adObjectToPermissionSID = (Get-ADUser -Identity $adObjectToPermission).sid
        }
        elseif ($objectType -eq "group") {
            $adObjectToPermissionSID = (Get-ADGroup -Identity $adObjectToPermission).sid
        }
        elseif ($objectType -eq "gmsa") {
            $adObjectToPermissionSID = (Get-ADServiceAccount -Identity $adObjectToPermission).sid
        }
        else {
            return $false
        }

        # Get the computer's distinguished name
        $computer = Get-ADComputer -Identity $adTargetComputer -Properties DistinguishedName
        $computerDN = $computer.DistinguishedName
        $computerADS = [ADSI]("LDAP://$computerDN")
        
        $ACEFullControl = New-Object DirectoryServices.ActiveDirectoryAccessRule($adObjectToPermissionSID, 'GenericAll', 'Allow')
        $computerADS.psbase.Get_ObjectSecurity().AddAccessRule($ACEFullControl)
        $computerADS.psbase.CommitChanges()

        return $true
    }
    catch {
        return $false
    }
}

Function Set-FullControlOnDC {
    try {
        $userToAction = $null          
        $userToAction = Get-ADUser -Filter { (Enabled -eq $true) -and (Department -eq "IT") } -SearchBase $ouEmployees -SearchScope OneLevel
            
        if ($null -ne $userToAction) {
            if ($userToAction.count -gt 1) {
                $userToAction = $userToAction | Get-Random
            }

            $dcTarget = Get-ADDomainController | Select-Object -First 1

            if (Set-FullControlOnComputer -adTargetComputer $dcTarget.Name -adObjectToPermission $userToAction.SamAccountName -objectType User) {
                Write-Host "      + permissions granted on domain controller: $($dcTarget.HostName)"
                Write-Host "        + permissions granted to: $($userToAction.SamAccountName)"
            }
            else {
                Write-Host "      - could not grant permissions on domain controller" -ForegroundColor Red    
            }
        }
        else {
            Write-Host "      - could not grant permissions on domain controller (no accounts found)" -ForegroundColor Red            
        }
    }
    catch {
        Write-Host "      - could not grant permissions on domain controller" -ForegroundColor Red
    }
}

Function Set-FullControlOnKrbtg {
    try {                       
        $userToAction = $null
        $userToAction = Get-ADUser -Filter { (Enabled -eq $true) -and (Department -eq "IT") } -SearchBase $ouEmployees -SearchScope OneLevel
        
        if ($null -ne $userToAction) {
            if ($userToAction.count -gt 1) {
                $userToAction = $userToAction | Get-Random
            }
              
            $result = Set-FullControlOnUser -adTargetUser krbtgt -adObjectToPermission $userToAction.SamAccountName -objectType user               

            if($result -eq $true){
                Write-Host "      + full control granted on KRBTGT$ to: $($userToAction.SamAccountName)"      
            }
            elseif($result -eq $false){
                Write-Host "      - could not grant full control on KRBTGT$  (no accounts found)" -ForegroundColor Red
            }
        }
        else {
            Write-Host "      - could not grant full control on KRBTGT$  (no accounts found)" -ForegroundColor Red
        }  
    }
    catch {
        Write-Host "      - could not grant full control on KRBTGT$" -ForegroundColor Red
    }
}

Function Set-FullControlOnUser {
    param(
        [string]$adTargetUser,  
        [string]$adObjectToPermission,
        [string]$objectType
    )

    try {        

        if ($objectType -eq "user") {
            $adObjectToPermissionSID = (Get-ADUser -Identity $adObjectToPermission).sid
        }
        elseif ($objectType -eq "group") {
            $adObjectToPermissionSID = (Get-ADGroup -Identity $adObjectToPermission).sid
        }
        elseif ($objectType -eq "gmsa") {
            $adObjectToPermissionSID = (Get-ADServiceAccount -Identity $adObjectToPermission).sid
        }
        else {
            return $false
        }

        # Get the computer's distinguished name
        $user = Get-ADComputer -Identity $adTargetUser -Properties DistinguishedName
        $userDN = $user.DistinguishedName
        $userADS = [ADSI]("LDAP://$userDN")
        
        $ACEFullControl = New-Object DirectoryServices.ActiveDirectoryAccessRule($adObjectToPermissionSID, 'GenericAll', 'Allow')
        $userADS.psbase.Get_ObjectSecurity().AddAccessRule($ACEFullControl)
        $userADS.psbase.CommitChanges()

        return $true
    }
    catch {
        return $false
    }
}

Function Set-GuestAccountToEnabled {
    try {        
        $accountGuest = Get-ADUser Guest 
        
        if ($accountGuest.Enabled -eq $True) {
            Write-Host "      + guest account already enabled"              
        }
        elseif ($accountGuest.Enabled -eq $False) {            
            Enable-ADAccount -Identity Guest
            Write-Host "      + guest account enabled"  
        }
    }
    catch {
        Write-Host "  - could not query guest account"  -ForegroundColor Red 
    }
}

Function Set-GPOLinkDelegation {
    #based on Elad Shamir's example, modified by me, need to scope this to an IT group, or Bloodhound, FD, Adalanche go nuts
    try {
        $identity = Get-ADUser -Filter { (Enabled -eq $true) -and (Department -eq "IT") } -SearchBase $ouEmployees -SearchScope OneLevel | Get-Random
        $identitySID = $identity.SID

        if ($null -ne $identity) {
            $gRSOPLogging = New-Object GUID b7b1b3de-ab09-4242-9e30-9980e5d322f7
            $gRSOPPlanning = New-Object GUID b7b1b3dd-ab09-4242-9e30-9980e5d322f7
            $gpOptions = New-Object GUID f30e3bbf-9ff0-11d1-b603-0000f80367c1
            $gpLink = New-Object GUID f30e3bbe-9ff0-11d1-b603-0000f80367c1
      
            # Base ACL.
            $adRights = [System.DirectoryServices.ActiveDirectoryRights] "ExtendedRight"
            $type = [System.Security.AccessControl.AccessControlType] "Allow"
            $inheritanceType = [System.DirectoryServices.ActiveDirectorySecurityInheritance] "All"

            $path = "AD:\$domainDN"
            $acl = Get-ACl -Path $path
        
            #new acl
            $ACL.AddAccessRule((New-Object System.DirectoryServices.ActiveDirectoryAccessRule $identitySID, $adRights, $type, $gRSOPLogging, $inheritanceType))
            $ACL.AddAccessRule((New-Object System.DirectoryServices.ActiveDirectoryAccessRule $identitySID, $adRights, $type, $gRSOPPlanning, $inheritanceType))
            $ACL.AddAccessRule((New-Object System.DirectoryServices.ActiveDirectoryAccessRule $identitySID, "GenericAll", $type, $gpOptions, $inheritanceType))
            $ACL.AddAccessRule((New-Object System.DirectoryServices.ActiveDirectoryAccessRule $identitySID, "GenericAll", $type, $gpLink, $inheritanceType))
        
            Set-ACL -Path $path -AclObject $acl 

            Write-Host "      + GPLink rights delegated to at root of domain ($($identity.SamAccountName))"
        }
        else {
            Write-Host "      - could not get SID of objects to permission" -ForegroundColor Red
        }
    }
    catch {
        Write-Host "      - could not delegate GPLink rights on root of domain" -ForegroundColor Red
    }
}

Function Set-GPORightsToITAdmins {
    try {
        $groupToPermission = Get-ADGroup -Filter { Name -like "IT - *" } | Get-Random 
        Set-GPPermission -All -TargetName $groupToPermission.SamAccountName -TargetType Group -PermissionLevel GpoEditDeleteModifySecurity | Out-Null
        Write-Host "      + rights delegated to domain users on ALL GPOs: $($groupToPermission.SamAccountName)"
    }
    catch {
        Write-Host "      + could not delegated rights on all GPOs to domain users"
    }  
}

Function Set-KrbtgtConstrainedDelegation {
    #grant Constrained Delegation to krbtgt
    try {
        $computerToAction = Get-ADComputer -Identity $attackBox
        
        # Define the service allowed for delegation
        $krbtgtSPN = "krbtgt/$domainSuffix"

        Set-ADObject -Identity $computerToAction -Replace @{'msDS-AllowedToDelegateTo' = $krbtgtSPN }

        Write-Host "      + constrained delegation to krbtgt set for: $($computerToAction.SamAccountName)"
    }
    catch {
        Write-Host "      - could not set constrained delegation to krbtgt for: $($computerToAction.SamAccountName)" -ForegroundColor Red
    }
}

Function Set-KrbtgtResourceBasedConstrainedDelegation {
    try {    
        $computerToAction = Get-ADComputer -Identity $attackBox

        $computerToActionSID = $computerToAction.SID

        # Get the krbtgt account
        $krbtgt = Get-ADUser -Filter { SamAccountName -eq "krbtgt" } -Properties msDS-AllowedToActOnBehalfOfOtherIdentity

        # Create a security descriptor for delegation
        $sd = New-Object Security.AccessControl.RawSecurityDescriptor -ArgumentList "O:SYG:SYD:(A;;CCDCLCSWRPWPDTLOCRSDRCWDWO;;;$computerToActionSID)"
        $sdBytes = New-Object byte[] ($sd.BinaryLength)
        $sd.GetBinaryForm($sdBytes, 0)

        # Apply RBCD delegation to krbtgt
        Set-ADUser -Identity $krbtgt.DistinguishedName -Replace @{'msDS-AllowedToActOnBehalfOfOtherIdentity' = $sdBytes }

        Write-Host "      + RBCD delegation to krbtgt set for: $($computerToAction.SamAccountName)"
    }
    catch {
        Write-Host "      - could not set RBCD delegation to krbtgt for: $($computerToAction.SamAccountName)" -ForegroundColor Red
    }
}

Function Set-LowEncryptionOnComputer {
    try {
        $computerToAction = $null
        $computerToAction = Get-ADComputer -Filter { Enabled -eq $True } -Properties Enabled -SearchBase $ouWorkstations
        $computerToAction = $computerToAction | Get-Random
        
        Set-ADComputer -Identity $computerToAction -Replace @{'msDs-SupportedEncryptionTypes' = (Get-Random -Minimum 1 -Maximum 7) }

        Write-Host "      + low encryption set on: $($computerToAction.SamAccountName)"
    }
    catch {
        Write-Host "      - could not set low encryption on: $($computerToAction.SamAccountName)" -ForegroundColor Red
    }
}

Function Set-LowEncryptionOnUsers {
    try {
        $userToAction = $null
        $userToAction = Get-ADUser -Filter { (Enabled -eq $true) -and (Department -eq "IT") } -SearchBase $ouEmployees -SearchScope OneLevel
        $userToAction = $userToAction | Get-Random

        if ($userToAction.Count -gt 1) {
            $userToAction = $userToAction | Get-Random
        }

        Set-ADUser -Identity $userToAction -Replace @{'msDs-SupportedEncryptionTypes' = (Get-Random -Minimum 1 -Maximum 7) }

        Write-Host "      + low encryption set on: $($userToAction.SamAccountName)"
    }
    catch {
        Write-Host "      - could not set low encryption on: $($userToAction.SamAccountName)" -ForegroundColor Red
    }
}

Function Set-MimikatzSPN {
    try {        
        $computerToAction = $null
        $computerToAction = Get-ADComputer -Filter { Enabled -eq $true } -Properties Enabled -SearchBase $ouWorkstations  
        $computerToAction = $computerToAction | Get-Random
             
            
        if ($null -ne $computerToAction) {
            if ($computerToAction.count -gt 1) {
                $computerToAction = $computerToAction | Get-Random
            }

            # Generate a new random GUID
            $newGUID = [guid]::NewGuid().ToString()          
            $newSPN = "E3514235-4B06-11D1-AB04-00C04FC2DCD2/$newGUID/$domainSuffix"

            Set-ADComputer -Identity $computerToAction -ServicePrincipalNames @{Add = $newSPN } 

            Write-Host "      + mimikatz SPN set on: $($computerToAction.SamAccountName)"
        }
        else {
            Write-Host "      - mimikatz SPN coult not be set (no accounts found)" -ForegroundColor Red            
        }
    }
    catch {
        Write-Host "      - mimikatz SPN coult not be set" -ForegroundColor Red
    }
}

Function Set-PasswordResetRights {
    param(
        [string]$objectName,
        [string]$targetOU,
        [string]$objectType
    )

    try {
        $adObject = [ADSI]("LDAP://" + $targetOU)

        if ($objectType -eq "user") {
            $objectSID = (Get-ADUser -Identity $objectName).sid
        }
        elseif ($objectType -eq "group") {
            $objectSID = (Get-ADGroup -Identity $objectName).sid
        }
        elseif ($objectType -eq "gmsa") {
            $objectSID = (Get-ADServiceAccount -Identity $objectName).sid
        }
        else {
            return $false
        }

        #reset password extended right
        $resetPasswordGUID = New-Object Guid "00299570-246d-11d0-a768-00aa006e0529" 
        #user objects
        $userObjectGUID = New-Object Guid "bf967aba-0de6-11d0-a285-00aa003049e2"
               
        $ACEPasswordReset = New-Object DirectoryServices.ActiveDirectoryAccessRule($objectSID , 'ExtendedRight', 'Allow', $resetPasswordGUID, 'Descendents', $userObjectGUID)
        $adObject.psbase.Get_objectsecurity().AddAccessRule($ACEPasswordReset)
        $adObject.psbase.CommitChanges()

        return $true
    }
    catch {
        return $false
    }

}

Function Set-PermissionsOnAdminSDHolder {                 
    try {
        $adminSDHolderDN = "CN=AdminSDHolder,CN=System," + (Get-ADDomain).DistinguishedName
                
        $userToAction = $null
        $userToAction = Get-ADUser -Filter { (Enabled -eq $true) -and (Department -eq "IT") } -SearchBase $ouEmployees -SearchScope OneLevel           
            
        if ($null -ne $userToAction) {
            if ($userToAction.count -gt 1) {
                $userToAction = $userToAction | Get-Random
            }
        }
                
        $userToActionSID = $userToAction.SID

        $permissions = [System.DirectoryServices.ActiveDirectoryRights]::ReadProperty, [System.DirectoryServices.ActiveDirectoryRights]::WriteProperty
                
        $ace = New-Object System.DirectoryServices.ActiveDirectoryAccessRule($userToActionSID, $permissions, [System.Security.AccessControl.AccessControlType]::Allow, [System.Guid]::New("1131f6ad-9c07-11d1-f79f-00c04fc2dcd2"))

        # Get the existing ACL of the adminSDHolder object
        $acl = Get-ACL -Path "AD:\$adminSDHolderDN"

        # Add the ACE to the ACL
        $acl.AddAccessRule($ace)

        Set-ACL -Path "AD:\$adminSDHolderDN" -AclObject $acl

        Write-Host "      + modified AdminSDHolder ($($userToAction.SamAccountName))"  

    }
    catch {
        Write-Host "      - could not modify AdminSDHolder" -ForegroundColor Red
    }
}

Function Set-PrivilegedAccountToDisabled {
    try {
        $userToAction = $null
        $userToAction = Get-ADUser -Filter { Enabled -eq $True } -Properties Enabled -SearchBase $ouEmployees -SearchScope OneLevel
        $userToAction = $userToAction | Get-Random 

        try {
            if ($null -ne $userToAction) {
                Set-ADUser -Identity $userToAction -Add @{'adminCount' = 1 }
                Set-ADuser -Identity $userToAction -Enabled $false                             
                Write-Host "      + adminCount set and account disabled: $($userToAction.SamAccountName)"               
            }
        }
        catch {
            Write-Host "      - adminCount/disabled could not be set: $($userToAction.SamAccountName)" -ForegroundColor Red
        }
    }
    catch {
        Write-Host "      - adminCount/disabled could not be set (no accounts to add)" -ForegroundColor Red
    }
}

Function Set-ResourceBasedConstrainedDelegationDomainController {       
    try {
        $computerToAction = Get-ADComputer $attackBox
    }
    catch {
        $computerToAction = Get-ADComputer -Filter * -SearchBase $ouServers -SearchScope Subtree | Get-Random
    }
                
    if ($null -ne $computerToAction) {
        try {
            $domainController = Get-ADDomainController -Discover | Select-Object -First 1
            $dcComputer = Get-ADComputer $domainController.Name
                         
            $newSD = New-Object Security.AccessControl.RawSecurityDescriptor "O:BAD:(A;;CCDCLCSWRPWPDTLOCRSDRCWDWO;;;$($computerToAction.SID))"                       
            $SDBytes = New-Object byte[] ($newSD.BinaryLength)
            $newSD.GetBinaryForm($SDBytes, 0)
            
            Set-ADComputer $dcComputer -Replace @{'msDS-AllowedToActOnBehalfOfOtherIdentity' = $SDBytes }
                                                        
            Write-Host "      + configured resource based constrained delegation: $($computerToAction.SamAccountName) -> $($dcComputer.SamAccountName)"
        }
        catch {
            Write-Host "      - could not configure RBCD: $($_.Exception.Message)" -ForegroundColor Red
        }
    }     
}

Function Set-UnconstrainedDelegationOnComputer {
    $computerToAction = $null
    $computerToAction = Get-ADComputer -Filter { Enabled -eq $True } -SearchBase $ouServers
            
    if ($null -ne $computerToAction) {        
        $computerToAction = $computerToAction | Get-Random

        try {                    
            $servicePrincipalName = $null    
            $servicePrincipalName = $servicePrincipalNames | Get-Random
            $servicePrincipalName = $servicePrincipalName + '/' + $computerTaoAction.Name

            $computerToAction | Set-ADComputer -TrustedForDelegation $True -ServicePrincipalNames @{Add = $servicePrincipalName }                
                    
            Write-Host "      + configured unconstrained delegation: $($computerToAction.SamAccountName)"              
        }
        catch {
            Write-Host "      - could not configure unconstrained delegation: $($computerToAction.SamAccountName)" -ForegroundColor Red  
        }
    }           
} 

Function Set-userPasswordAttribute {
    $userToAction = $null
    $userToAction = Get-ADUser -Filter { Enabled -eq $True } -Properties Enabled -SearchBase $ouEmployees -SearchScope OneLevel
    $userToAction = $userToAction | Get-Random

    try {
        if ($null -ne $userToAction) {

            $userPassword = New-ComplexPassword -passwordLength 14

            Set-ADAccountPassword -Identity $userToAction -Reset -NewPassword (ConvertTo-SecureString -AsPlainText "$userPassword" -Force) 

            Set-ADUser -Identity $userToAction -Add @{'userPassword' = $userPassword }                     
            Write-Host "      + userPassword set: $($userToAction.SamAccountName)"               
        }
        else {
            Write-Host "      ~ no accounts to update" -ForegroundColor Yellow
        }
    }
    catch {
        Write-Host "      - userPassword could not be set: $($userToAction.SamAccountName)" -ForegroundColor Red
    }    
}


#end functions

#default paths 
$logFileDate = Get-Date -Format "yyyy-MM-dd_HHmmss"
$scriptPath = split-path -parent $MyInvocation.MyCommand.Definition
$fLogFile = "$scriptPath\AD-Lab-StructureData-$logFileDate.log"

Start-Transcript -Path $fLogFile | Out-Null

Write-Host "=============================================================="
Write-Host "=               Active Directory Lab Creator                 ="
Write-Host "=                                                            ="
Write-Host "=      This script will create a simple AD structure and     ="
Write-Host "=     fill it with objects and issues representing a real    ="
Write-Host "=                     organization.                          ="
Write-Host "=                                                            ="
Write-Host "=                       dcdiagfix                            ="
Write-Host "=============================================================="

try {
    $domain = Get-ADDomain
    $domainDN = $domain.DistinguishedName
    $domainSuffix = $domain.DNSRoot    
}
catch {
    Write-Host " - could not contain domain" -ForegroundColor Red
    Write-Host "Error: $($_.Exception.Message)"
    Exit
}

Write-Host "+ logfile:  $fLogFile"
Write-Host "--------------------------------------------------------------"
Write-Host "+ domain:           $domainSuffix"
Write-Host "+ environment size: $environmentSize"
Write-Host "--------------------------------------------------------------"
Write-Host ""


if ($domainBase -eq "") {
    $domainBase = Read-Host "Enter the base OU name i.e. _MyLab"    
}

Write-Host ""
Write-Host "--------------------------------------------------------------"
Write-Host "--configuration settings--------------------------------------"

Write-Host "+ default password:            $passwordDefault"
Write-Host "+ attack box:                  $attackBox"
Write-Host "+ enable recycle bin:          $enableRecycleBin "
Write-Host "+ implement config changes:    $implementADConfigurationChanges"
Write-Host "+ implement default actions:   $implementActionAccountChange"
Write-Host "+ implement misconfigurations: $implementMisconfigurations"
Write-Host "+ implement object quarantine: $quarantineObjects "
Write-Host "+ continue on error:           $continueOnError"
Write-Host ""

Write-Host "--------------------------------------------------------------"
Write-Host "--checking user object data-----------------------------------" -ForegroundColor Cyan
Write-Host "--------------------------------------------------------------"
 
if ($offlineUserData -ne "") {
    try {
        if (Test-Path -Path $offlineUserData) {
            try {
                $usersToCreate = Get-Content -Path $offlineUserData -Raw | ConvertFrom-Json                
            } 
            catch {
                Write-Host "- failed to import offline data file, ensure the file contains valid JSON" -ForegroundColor Red
                if ($continueOnError -eq $false) {
                    Exit
                }                    
            }
        }
        else {
            Write-Host "- could not find offline data file, ensure the file exists." -ForegroundColor Red
            if ($continueOnError -eq $false) {        
                Exit
            } 
        }
    }
    catch {
        Write-Host "- offline data file not valid, ensure it exists and is a valid JSON file." -ForegroundColor Red

        if ($continueOnError -eq $false) {
            Exit
        } 
    }
}
elseif ($offlineUserData -eq "") {
    #try get user accounts from randomuser.me api, this supports a maximum of 5000 objects, get 5000 objects then do some trickery by building names using a selection of random values

    Write-Host "+ no offline data file provided, attempting to download"

    try {
        $usersToCreate = Invoke-RestMethod -Uri "https://randomuser.me/api/?results=5000&inc=name,location,nat&nat=$userCountryCodes&dl" | Select-Object -ExpandProperty Results
        Write-Host "+ user data downloaded"
    }
    catch {
        Write-Host "- could not download user object data"
        Write-Host "- could not connect to https://randomuser.me api and no offline file provided, exiting" -ForegroundColor Red
        Exit
    }
}
 
#build the naming for the base OU
$domainBaseLocation = "OU=$domainBase,$domainDN"
$baseOUAdmin = "OU=Administrative,$domainBaseLocation"

#convert the default password to a securepassword
$passwordSecure = ConvertTo-SecureString -String "$passwordDefault" -AsPlainText -Force

#base OU structure
$baseOUS = $null
$baseOUS = @(
    @{ID = 0; Name = "$domainBase"; Path = "$domainDN"; DN = "OU=$domainBase,$domainDN" },

    @{ID = 1; Name = "_New"; Path = "$domainBaseLocation"; DN = "OU=_New,$domainBaseLocation"; Code = "defNew" },
    @{ID = 2; Name = "Computer"; Path = "OU=_New,$domainBaseLocation"; DN = "OU=Computer,OU=_New,$domainBaseLocation"; Code = "defNewComputer" },
    @{ID = 3; Name = "User"; Path = "OU=_New,$domainBaseLocation"; DN = "OU=User,OU=_New,$domainBaseLocation"; Code = "defNewUser" },

    @{ID = 4; Name = "_Expired"; Path = "$domainBaseLocation"; DN = "OU=_Expired,$domainBaseLocation" },
    @{ID = 5; Name = "Employees"; Path = "OU=_Expired,$domainBaseLocation"; DN = "OU=Employees,OU=_Expired,$domainBaseLocation"; Code = "defEmployeesExpired" },
    @{ID = 6; Name = "Groups"; Path = "OU=_Expired,$domainBaseLocation"; DN = "OU=Groups,OU=_Expired,$domainBaseLocation"; Code = "defGroupsExpired" },
    @{ID = 7; Name = "Servers"; Path = "OU=_Expired,$domainBaseLocation"; DN = "OU=Servers,OU=_Expired,$domainBaseLocation"; Code = "defServersExpired" },
    @{ID = 8; Name = "Workstations"; Path = "OU=_Expired,$domainBaseLocation"; DN = "OU=Workstations,OU=_Expired,$domainBaseLocation"; Code = "defWorkstationsExpired" },

    @{ID = 9; Name = "Administrative"; Path = "$domainBaseLocation"; DN = "OU=Administrative,$domainBaseLocation"; Code = "defAdmin" },
    @{ID = 10; Name = "Confidential"; Path = "$domainBaseLocation"; DN = "OU=Confidential,$domainBaseLocation"; Code = "defConfidential" },
    @{ID = 11; Name = "Departments"; Path = "$domainBaseLocation"; DN = "OU=Departments,$domainBaseLocation"; Code = "defDepartments" },
    @{ID = 12; Name = "Employees"; Path = "$domainBaseLocation"; DN = "OU=Employees,$domainBaseLocation"; Code = "defEmployees" },
    @{ID = 13; Name = "VIPs"; Path = "OU=Employees,$domainBaseLocation"; DN = "OU=VIPs,OU=Employees,$domainBaseLocation"; Code = "defEmployeesVips" },
    @{ID = 14; Name = "Groups"; Path = "$domainBaseLocation"; DN = "OU=Groups,$domainBaseLocation"; Code = "defGroups" },
    @{ID = 15; Name = "Quarantined"; Path = "$domainBaseLocation"; DN = "OU=Quarantined,$domainBaseLocation" },
    @{ID = 16; Name = "Employees"; Path = "OU=Quarantined,$domainBaseLocation"; DN = "OU=Employees,OU=Quarantined,$domainBaseLocation"; Code = "defEmployeesQuarantined" },
    @{ID = 17; Name = "Groups"; Path = "OU=Quarantined,$domainBaseLocation"; DN = "OU=Groups,OU=Quarantined,$domainBaseLocation"; Code = "defGroupsQuarantined" },
    @{ID = 18; Name = "Servers"; Path = "OU=Quarantined,$domainBaseLocation"; DN = "OU=Servers,OU=Quarantined,$domainBaseLocation"; Code = "defServersQuarantined" },
    @{ID = 19; Name = "Workstations"; Path = "OU=Quarantined,$domainBaseLocation"; DN = "OU=Workstations,OU=Quarantined,$domainBaseLocation"; Code = "defWorkstationsQuarantined" },

    @{ID = 20; Name = "Servers"; Path = "$domainBaseLocation"; DN = "OU=Servers,$domainBaseLocation"; Code = "defServers" },
    @{ID = 21; Name = "Workstations"; Path = "$domainBaseLocation"; DN = "OU=Workstations,$domainBaseLocation"; Code = "defWorkstations" }
    @{ID = 22; Name = "Engineering"; Path = "OU=Workstations,$domainBaseLocation"; DN = "OU=Engineering,OU=Workstations,$domainBaseLocation"; Code = "defEngineeringWorkstations" },
    @{ID = 23; Name = "Field"; Path = "OU=Workstations,$domainBaseLocation"; DN = "OU=Field,OU=Workstations,$domainBaseLocation"; Code = "defFieldWorkstations" }, 
    @{ID = 24; Name = "Kiosks"; Path = "OU=Workstations,$domainBaseLocation"; DN = "OU=Kiosks,OU=Workstations,$domainBaseLocation"; Code = "defKiosksWorkstations" },
    @{ID = 25; Name = "VDI"; Path = "OU=Workstations,$domainBaseLocation"; DN = "OU=VDI,OU=Workstations,$domainBaseLocation"; Code = "defVDIWorkstations" }
)

$tieringOUs = $null

$tieringOUs = @(
    @{ID = 0; Tier = "Tier0"; Name = "Tier0"; DN = "OU=Tier0,$baseOUAdmin"; Path = "$baseOUAdmin"; Code = "" }
    @{ID = 1; Tier = "Tier0"; Name = "Accounts"; DN = "OU=Accounts,OU=Tier0,$baseOUAdmin"; Path = "OU=Tier0,$baseOUAdmin"; Code = "" }
    @{ID = 2; Tier = "Tier0"; Name = "Admin"; DN = "OU=Admin,OU=Accounts,OU=Tier0,$baseOUAdmin"; Path = "OU=Accounts,OU=Tier0,$baseOUAdmin"; Code = "tierAccountsAdmin" }
    @{ID = 3; Tier = "Tier0"; Name = "Service"; DN = "OU=Service,OU=Accounts,OU=Tier0,$baseOUAdmin"; Path = "OU=Accounts,OU=Tier0,$baseOUAdmin"; Code = "tierAccountsService" }
    @{ID = 4; Tier = "Tier0"; Name = "Shared"; DN = "OU=Shared,OU=Accounts,OU=Tier0,$baseOUAdmin"; Path = "OU=Accounts,OU=Tier0,$baseOUAdmin"; Code = "" }
    @{ID = 5; Tier = "Tier0"; Name = "Test"; DN = "OU=Test,OU=Accounts,OU=Tier0,$baseOUAdmin"; Path = "OU=Accounts,OU=Tier0,$baseOUAdmin"; Code = "tierAccountsTest" }
    @{ID = 6; Tier = "Tier0"; Name = "Groups"; DN = "OU=Groups,OU=Tier0,$baseOUAdmin"; Path = "OU=Tier0,$baseOUAdmin"; Code = "" }
    @{ID = 7; Tier = "Tier0"; Name = "Application"; DN = "OU=Application,OU=Groups,OU=Tier0,$baseOUAdmin"; Path = "OU=Groups,OU=Tier0,$baseOUAdmin"; Code = "" }
    @{ID = 8; Tier = "Tier0"; Name = "Capability"; DN = "OU=Capability,OU=Groups,OU=Tier0,$baseOUAdmin"; Path = "OU=Groups,OU=Tier0,$baseOUAdmin"; Code = "" }
    @{ID = 9; Tier = "Tier0"; Name = "GMSA"; DN = "OU=GMSA,OU=Groups,OU=Tier0,$baseOUAdmin"; Path = "OU=Groups,OU=Tier0,$baseOUAdmin"; Code = "tierGroupsGMSA" }
    @{ID = 10; Tier = "Tier0"; Name = "GroupPolicy"; DN = "OU=GroupPolicy,OU=Groups,OU=Tier0,$baseOUAdmin"; Path = "OU=Groups,OU=Tier0,$baseOUAdmin"; Code = "" }
    @{ID = 11; Tier = "Tier0"; Name = "Password Policy"; DN = "OU=Password Policy,OU=Groups,OU=Tier0,$baseOUAdmin"; Path = "OU=Groups,OU=Tier0,$baseOUAdmin"; Code = "" }
    @{ID = 12; Tier = "Tier0"; Name = "Restriction"; DN = "OU=Restriction,OU=Groups,OU=Tier0,$baseOUAdmin"; Path = "OU=Groups,OU=Tier0,$baseOUAdmin"; Code = "" }
    @{ID = 13; Tier = "Tier0"; Name = "Role"; DN = "OU=Role,OU=Groups,OU=Tier0,$baseOUAdmin"; Path = "OU=Groups,OU=Tier0,$baseOUAdmin"; Code = "" }
    @{ID = 14; Tier = "Tier0"; Name = "Servers"; DN = "OU=Servers,OU=Tier0,$baseOUAdmin"; Path = "OU=Tier0,$baseOUAdmin"; Code = "" }
    @{ID = 15; Tier = "Tier0"; Name = "Workstations (PAW)"; DN = "OU=Workstations (PAW),OU=Tier0,$baseOUAdmin"; Path = "OU=Tier0,$baseOUAdmin"; Code = "" }

    @{ID = 16; Tier = "Tier1"; Name = "Tier1"; DN = "OU=Tier1,$baseOUAdmin"; Path = "$baseOUAdmin"; Code = "" }		
    @{ID = 17; Tier = "Tier1"; Name = "Accounts"; DN = "OU=Accounts,OU=Tier1,$baseOUAdmin"; Path = "OU=Tier1,$baseOUAdmin"; Code = "" }
    @{ID = 18; Tier = "Tier1"; Name = "Admin"; DN = "OU=Admin,OU=Accounts,OU=Tier1,$baseOUAdmin"; Path = "OU=Accounts,OU=Tier1,$baseOUAdmin"; Code = "tierAccountsAdmin" }		
    @{ID = 19; Tier = "Tier1"; Name = "Service"; DN = "OU=Service,OU=Accounts,OU=Tier1,$baseOUAdmin"; Path = "OU=Accounts,OU=Tier1,$baseOUAdmin"; Code = "" }
    @{ID = 20; Tier = "Tier1"; Name = "Shared"; DN = "OU=Shared,OU=Accounts,OU=Tier1,$baseOUAdmin"; Path = "OU=Accounts,OU=Tier1,$baseOUAdmin"; Code = "" }        
    @{ID = 21; Tier = "Tier1"; Name = "Groups"; DN = "OU=Groups,OU=Tier1,$baseOUAdmin"; Path = "OU=Tier1,$baseOUAdmin"; Code = "" }
    @{ID = 22; Tier = "Tier1"; Name = "Servers"; DN = "OU=Servers,OU=Tier1,$baseOUAdmin"; Path = "OU=Tier1,$baseOUAdmin"; Code = "" }
    @{ID = 23; Tier = "Tier1"; Name = "Workstations (PAW)"; DN = "OU=Workstations (PAW),OU=Tier1,$baseOUAdmin"; Path = "OU=Tier1,$baseOUAdmin"; Code = "" }

    @{ID = 24; Tier = "Tier2"; Name = "Tier2"; DN = "OU=Tier2,$baseOUAdmin"; Path = "$baseOUAdmin"; Code = "" }		
    @{ID = 25; Tier = "Tier2"; Name = "Accounts"; DN = "OU=Accounts,OU=Tier2,$baseOUAdmin"; Path = "OU=Tier2,$baseOUAdmin"; Code = "" }
    @{ID = 26; Tier = "Tier2"; Name = "Admin"; DN = "OU=Admin,OU=Accounts,OU=Tier2,$baseOUAdmin"; Path = "OU=Accounts,OU=Tier2,$baseOUAdmin"; Code = "tierAccountsAdmin" }
    @{ID = 27; Tier = "Tier2"; Name = "Groups"; DN = "OU=Groups,OU=Tier2,$baseOUAdmin"; Path = "OU=Tier2,$baseOUAdmin"; Code = "" }
    @{ID = 28; Tier = "Tier2"; Name = "Workstations (PAW)"; DN = "OU=Workstations (PAW),OU=Tier2,$baseOUAdmin"; Path = "OU=Tier2,$baseOUAdmin"; Code = "" }

    @{ID = 29; Tier = "TierCloud"; Name = "TierCloud"; DN = "OU=TierCloud,$baseOUAdmin"; Path = "$baseOUAdmin"; Code = "" }
    @{ID = 30; Tier = "TierCloud"; Name = "Accounts"; DN = "OU=Accounts,OU=TierCloud,$baseOUAdmin"; Path = "OU=TierCloud,$baseOUAdmin"; Code = "" }
    @{ID = 31; Tier = "TierCloud"; Name = "Admin"; DN = "OU=Admin,OU=Accounts,OU=TierCloud,$baseOUAdmin"; Path = "OU=Accounts,OU=TierCloud,$baseOUAdmin"; Code = "tierAccountsAdmin" }
    @{ID = 32; Tier = "TierCloud"; Name = "Groups"; DN = "OU=Groups,OU=TierCloud,$baseOUAdmin"; Path = "OU=TierCloud,$baseOUAdmin"; Code = "" }
    @{ID = 33; Tier = "TierCloud"; Name = "Servers"; DN = "OU=Servers,OU=TierCloud,$baseOUAdmin"; Path = "OU=TierCloud,$baseOUAdmin"; Code = "" }
    @{ID = 34; Tier = "TierCloud"; Name = "Workstations (PAW)"; DN = "OU=Workstations (PAW),OU=TierCloud,$baseOUAdmin"; Path = "OU=TierCloud,$baseOUAdmin"; Code = "" }
)


#Capability
$capabilityGroups = @(
    @{ID = 0; GroupName = "ActiveDirectory-DHCP-Administrators_CG"; Description = "DHCP - Administrators" },
    @{ID = 1; GroupName = "ActiveDirectory-DHCP-ReadOnly_CG"; Description = "DHCP - Read Only" },
    @{ID = 2; GroupName = "ActiveDirectory-LAPS-Passwords_All_CG"; Description = "LAPS - ALL Passwords" },
    @{ID = 3; GroupName = "ActiveDirectory-LAPS-Passwords_DSRM_CG"; Description = "LAPS - DSRM Passwords" },
    @{ID = 4; GroupName = "ActiveDirectory-LAPS-Passwords_Server_CG"; Description = "LAPS - Server Passwords" },
    @{ID = 5; GroupName = "ActiveDirectory-LAPS-Passwords_Workstation_CG"; Description = "LAPS - Workstation Passwords" },
    @{ID = 6; GroupName = "ActiveDirectory_ComputerObjects_CreateDelete_Servers_CG"; Description = "Computer Objects - Create/Delete - Servers" },
    @{ID = 7; GroupName = "ActiveDirectory_ComputerObjects_CreateDelete_Tier1_PAW_CG"; Description = "Computer Objects - Create/Delete - PAWs - Tier 1" },
    @{ID = 8; GroupName = "ActiveDirectory_ComputerObjects_CreateDelete_Tier2_PAW_CG"; Description = "Computer Objects - Create/Delete - PAWs - Tier 2" },
    @{ID = 9; GroupName = "ActiveDirectory_ComputerObjects_CreateDelete_TierCloud_PAW_CG"; Description = "Computer Objects - Create/Delete - PAWs - TierCloud" },
    @{ID = 10; GroupName = "ActiveDirectory_ComputerObjects_CreateDelete_Workstations_CG"; Description = "Computer Objects - Create/Delete - Workstations" },
    @{ID = 11; GroupName = "ActiveDirectory_ComputerObjects_CreateDelete_Servers_CG"; Description = "Computer Objects - Create/Delete - Servers" },
    @{ID = 12; GroupName = "ActiveDirectory_GroupObjects_CreateDelete_Groups_CG"; Description = "Group Objects - Create/Delete - Groups" },
    @{ID = 13; GroupName = "ActiveDirectory_GroupObjects_CreateDelete_Tier1_Groups_CG"; Description = "Group Objects - Create/Delete - Groups - Tier 1" },
    @{ID = 14; GroupName = "ActiveDirectory_GroupObjects_CreateDelete_Tier2_Groups_CG"; Description = "Group Objects - Create/Delete - Groups - Tier 2" },
    @{ID = 15; GroupName = "ActiveDirectory_GroupObjects_CreateDelete_TierCloud_Groups_CG"; Description = "Group Objects - Create/Delete - Groups - TierCloud" },
    @{ID = 16; GroupName = "ActiveDirectory_GroupObjects_ModifyMembers_Departments_CG"; Description = "Group Objects - ModifyMembers - Departments" },
    @{ID = 17; GroupName = "ActiveDirectory_GroupObjects_ModifyMembers_Groups_CG"; Description = "Group Objects - ModifyMembers - Groups" },
    @{ID = 18; GroupName = "ActiveDirectory_GroupObjects_ModifyMembers_Tier1_Groups_CG"; Description = "Group Objects - ModifyMembers - Groups - Tier 1" },
    @{ID = 19; GroupName = "ActiveDirectory_GroupObjects_ModifyMembers_Tier2_Groups_CG"; Description = "Group Objects - ModifyMembers - Groups - Tier 2" },
    @{ID = 20; GroupName = "ActiveDirectory_GroupObjects_ModifyMembers_TierCloud_Groups_CG"; Description = "Group Objects - ModifyMembers - Groups - TierCloud" },
    @{ID = 21; GroupName = "ActiveDirectory_UserObjects_CreateDelete_Employees_CG"; Description = "User Objects - Create/Delete - Employees" },
    @{ID = 22; GroupName = "ActiveDirectory_UserObjects_CreateDelete_Tier1_Accounts_CG"; Description = "User Objects - Create/Delete - Tier 1" },
    @{ID = 23; GroupName = "ActiveDirectory_UserObjects_CreateDelete_Tier2_Accounts_CG"; Description = "User Objects - Create/Delete - Tier 2" },
    @{ID = 24; GroupName = "ActiveDirectory_UserObjects_CreateDelete_TierCloud_Accounts_CG"; Description = "User Objects - Create/Delete - TierCloud" },
    @{ID = 25; GroupName = "ActiveDirectory_UserObjects_ModifyAccountControl_CG"; Description = "User Objects - Modify Account Control" },
    @{ID = 26; GroupName = "ActiveDirectory_UserObjects_Modify_IPPhone_CG"; Description = "User Objects - Modify - IPPhone" },
    @{ID = 27; GroupName = "ActiveDirectory_UserObjects_ResetPasswords_Employees_CG"; Description = "User Objects - Reset Passwords - Employees" },
    @{ID = 28; GroupName = "ActiveDirectory_UserObjects_ResetPasswords_ServiceAccounts_CG"; Description = "User Objects - Reset Passwords - Service Account" },
    @{ID = 29; GroupName = "ActiveDirectory_UserObjects_ResetPasswords_Tier1_Accounts_CG"; Description = "User Objects - Reset Passwords - Tier 1" },
    @{ID = 30; GroupName = "ActiveDirectory_UserObjects_ResetPasswords_Tier2_Accounts_CG"; Description = "User Objects - Reset Passwords - Tier 2" },
    @{ID = 31; GroupName = "CertificateAuthority_Auditor_CG"; Description = "Certificate Auditor" },
    @{ID = 32; GroupName = "CertificateAuthority_Administrator_CG"; Description = "Certificate Administrator - Manages CA Configuration" },
    @{ID = 33; GroupName = "CertificateAuthority_BackupOperator_CG"; Description = "Certificate Backup Manager" },
    @{ID = 34; GroupName = "CertificateAuthority_CertificateManager_CG"; Description = "Certificate Manager - Manages Certificates" },
    @{ID = 35; GroupName = "GroupPolicy_CreateDelete_CG"; Description = "Group Policy - Create/Delete - All" },
    @{ID = 36; GroupName = "GroupPolicy_LinkGPO_Employees_CG"; Description = "Group Policy - Link - Employees" },
    @{ID = 37; GroupName = "GroupPolicy_LinkGPO_Root_CG"; Description = "Group Policy - Link - Root" },
    @{ID = 38; GroupName = "GroupPolicy_LinkGPO_Servers_CG"; Description = "Group Policy - Link - Servers" },
    @{ID = 39; GroupName = "GroupPolicy_LinkGPO_Workstations_CG"; Description = "Group Policy - Link - Workstations" },
    @{ID = 40; GroupName = "Servers-ALL-LocalAdmin_CG"; Description = "Servers - Local Administrators" },
    @{ID = 41; GroupName = "Workstations-ALL-LocalAdmin_CG"; Description = "Workstations - Local Administrators" }
)

#restriction groups
$restrictionGroups = @(
    @{ID = 0; GroupName = "Deny_Logon_Locally_ALL_CG"; Description = "Deny Logon Locally - Everywhere" },
    @{ID = 1; GroupName = "Deny_Logon_Locally_Tier0_CG"; Description = "Deny Logon Locally - Tier0" },
    @{ID = 2; GroupName = "Deny_Logon_Locally_Tier1_CG"; Description = "Deny Logon Locally - Tier1" },
    @{ID = 3; GroupName = "Deny_Logon_Locally_Tier2_CG"; Description = "Deny Logon Locally - Tier2" },
    @{ID = 4; GroupName = "Deny_Logon_Locally_TierCloud_CG"; Description = "Deny Logon Locally - TierCloud" },
    @{ID = 5; GroupName = "Deny_Logon_Locally_ServiceAccounts_CG"; Description = "Deny Logon Locally - ServiceAccounts" },

    @{ID = 6; GroupName = "Allow_Logon_Locally_ALL_CG"; Description = "Allow Logon Locally - Everywhere" },
    @{ID = 7; GroupName = "Allow_Logon_Locally_Tier0_CG"; Description = "Allow Logon Locally - Tier0" },
    @{ID = 8; GroupName = "Allow_Logon_Locally_Tier1_CG"; Description = "Allow Logon Locally - Tier1" },
    @{ID = 9; GroupName = "Allow_Logon_Locally_Tier2_CG"; Description = "Allow Logon Locally - Tier2" },
    @{ID = 10; GroupName = "Allow_Logon_Locally_TierCloud_CG"; Description = "Allow Logon Locally - TierCloud" },
    @{ID = 11; GroupName = "Allow_Logon_Locally_ServiceAccounts_CG"; Description = "Allow Logon Locally - ServiceAccounts" }

    @{ID = 12; GroupName = "Replace_Domain_Users"; Description = "Replace Default Domain Users to Replace Domain Users" }
)

#gpo filter groups
$groupPolicyFilterGroups = @(
    @{ID = 0; GroupName = "GroupPolicy_Filter_UserAccounts_Admin"; Description = "GPOFilter - User Accounts - Admin Accounts Only" },
    @{ID = 1; GroupName = "GroupPolicy_Filter_PatchGroup_01"; Description = "GPOFilter - PatchGroup - 01" }
    @{ID = 2; GroupName = "GroupPolicy_Filter_PatchGroup_02"; Description = "GPOFilter - PatchGroup - 02" }
    @{ID = 3; GroupName = "GroupPolicy_Filter_PatchGroup_03"; Description = "GPOFilter - PatchGroup - 03" }    
    @{ID = 4; GroupName = "GroupPolicy_Filter_LegalNotice_Exempt"; Description = "GPOFilter - Legal Notice Exempt" }   
)

#password policy groups
$passwordPolicyGroups = @(
    @{ID = 0; GroupName = "FGPP_PrivilegedUsers"; Description = "FGPP - Privileged Users" },    
    @{ID = 1; GroupName = "FGPP_Contractors"; Description = "FGPP - Contractors" },
    @{ID = 2; GroupName = "FGPP_HighSecurity"; Description = "FGPP -  High Security" },
    @{ID = 3; GroupName = "FGPP_ServiceAccounts_Legacy"; Description = "FGPP - Service Accounts - Legacy" },
    @{ID = 4; GroupName = "FGPP_ServiceAccounts_Default"; Description = "FGPP - Service Accounts" }
)

#role groups
#currently over permissioned, will be fixed once delegation is fully complete 
#don't use Remote Management Users but it's required for invoke-command
$roleGroups = @{
    TC_Admins_RG                = @{
        Description = "Cloud - Admins"
        MemberOf    = @("Deny_Logon_Locally_Tier0_CG", "Deny_Logon_Locally_Tier1_CG", "Deny_Logon_Locally_Tier2_CG", "Allow_Logon_Locally_TierCloud_CG")
    }
    T2_HelpDesk_RG              = @{
        Description = "T2 - Helpdesk"
        MemberOf    = @("Account Operators", "ActiveDirectory-DHCP-ReadOnly_CG", "ActiveDirectory-LAPS-Passwords_Workstation_CG", "ActiveDirectory_ComputerObjects_CreateDelete_Workstations_CG", "ActiveDirectory_UserObjects_CreateDelete_Employees_CG", "ActiveDirectory_UserObjects_ResetPasswords_Employees_CG", "Allow_Logon_Locally_Tier2_CG", "Deny_Logon_Locally_Tier0_CG", "Deny_Logon_Locally_Tier1_CG", "Deny_Logon_Locally_TierCloud_CG")
    }
    T2_DesktopSupport_Global_RG = @{
        Description = "T2 - Desktop Support"
        MemberOf    = @("Account Operators", "ActiveDirectory-DHCP-ReadOnly_CG", "ActiveDirectory-LAPS-Passwords_Workstation_CG", "ActiveDirectory_ComputerObjects_CreateDelete_Workstations_CG", "Workstations-ALL-LocalAdmin_CG", "Allow_Logon_Locally_Tier2_CG", "ActiveDirectory_GroupObjects_ModifyMembers_Groups_CG", "Deny_Logon_Locally_Tier0_CG", "Deny_Logon_Locally_Tier1_CG", "Deny_Logon_Locally_TierCloud_CG")
    }
    T2_VIP_Support_RG           = @{
        Description = "T2 - Desktop Support"
        MemberOf    = @("Account Operators", "Allow_Logon_Locally_Tier2_CG", "Deny_Logon_Locally_Tier0_CG", "Deny_Logon_Locally_Tier1_CG", "Deny_Logon_Locally_TierCloud_CG")
    }    
    T1_ServerAdmin_Global_RG    = @{
        Description = "T1 - Server Admin - Global"
        MemberOf    = @("Account Operators", "ActiveDirectory-DHCP-Administrators_CG", "Allow_Logon_Locally_Tier1_CG", "ActiveDirectory-LAPS-Passwords_Server_CG", "ActiveDirectory_ComputerObjects_CreateDelete_Servers_CG", "ActiveDirectory_GroupObjects_ModifyMembers_Groups_CG", "Servers-ALL-LocalAdmin_CG", "Deny_Logon_Locally_Tier0_CG", "Deny_Logon_Locally_Tier2_CG", "Deny_Logon_Locally_TierCloud_CG")
    }
    T1_NetworkAdmin_Global_RG   = @{
        Description = "T1 - Network Admin - Global"
        MemberOf    = @("Remote Management Users", "DNSAdmins")
    }
    T0_Admins_Global_RG         = @{
        Description = "Tier 0 - Admins"
        MemberOf    = @("Domain Admins", "Remote Management Users", "Allow_Logon_Locally_Tier0_CG", "Deny_Logon_Locally_Tier1_CG", "Deny_Logon_Locally_Tier2_CG", "Deny_Logon_Locally_TierCloud_CG")
    }

    TC_CloudAdmins_RG           = @{
        Description = "Tier Cloud -Admins"
        MemberOf    = @("Deny_Logon_Locally_Tier0_CG", "Deny_Logon_Locally_Tier1_CG", "Deny_Logon_Locally_Tier2_CG", "Allow_Logon_Locally_TierCloud_CG")
    }

}

#used to simulate real life actions, currently these are over permissioned as they are added to the account operators group, but will be remediated when tiering model is fully implemented
#accounts created to simulate admin actions 
$actionAccounts = @(
    @{ID = "domainadmin"; Tier = "Tier0"; TierGroup = "T0_Admins_Global_RG"; AccountName = "domain-admin" }
    @{ID = "rogue"; Tier = "Tier0"; TierGroup = "T0_Admins_Global_RG"; AccountName = "rogue-admin" }
    @{ID = "network"; Tier = "Tier1"; TierGroup = "T1_NetworkAdmin_Global_RG"; AccountName = "network-admin" }
    @{ID = "server"; Tier = "Tier1"; TierGroup = "T1_ServerAdmin_Global_RG"; AccountName = "server-admin" }
    @{ID = "desktop"; Tier = "Tier2"; TierGroup = "T2_DesktopSupport_Global_RG"; AccountName = "desktop-admin" }
    @{ID = "helpdesk"; Tier = "Tier2"; TierGroup = "T2_HelpDesk_RG"; AccountName = "helpdesk-admin" }
    @{ID = "cloud"; Tier = "TierCloud"; TierGroup = "TC_CloudAdmins_RG"; AccountName = "cloud-admin" }    
    @{ID = "vipadmin"; Tier = "Tier2"; TierGroup = "T2_VIP_Support_RG"; AccountName = "vip-admin" }        
)

#gmsaAccounts used for delegations and delegation
$gmsaAccounts = @(
    #replicate, password reset, priv account password reset, create user accounts
    @{ID = "gmsa_ILMSync"; Permission = "createuseraccounts"; GROUP = "gmsa_ilmsync_patrp"; DESCRIPTION = "ILM User Sync Account" }
    @{ID = "gmsa_CloudSync"; Permission = "replicate"; GROUP = "gmsa_cloudsync_patrp"; DESCRIPTION = "CloudSync" }
    @{ID = "gmsa_SSPR"; Permission = "password"; GROUP = "gmsa_sspr_patrp"; DESCRIPTION = "Reset Employee Passwords" }
    @{ID = "gmsa_PAM"; Permission = "privpassword"; GROUP = "gmsa_pam_patrp"; DESCRIPTION = "Reset Privilege Account Passwords" }  
)

#service accounts, also used for actions
$serviceAccounts = @(
    @{ID = "svc-callmanager"; Permission = "Account Operators"; SPN = "http/callmanager.$($domainSuffix)" }
    @{ID = "svc-onboarding"; Permission = "Account Operators"; SPN = "" }
    @{ID = "svc-offboarding"; Permission = "Account Operators"; SPN = "" }
    @{ID = "svc-pam"; Permission = "Account Operators"; SPN = "http/pam.$($domainSuffix)" }
    @{ID = "svc-sharepoint"; Permission = "DCSync"; SPN = "http/sharepoint.$($domainSuffix)" }
)

#departments and job roles for new employees
$departments = @(
    @{"Name" = "Accounting"; Positions = @("Accounting Manager", "Accounts Clerk", "Data Entry", "Cost Accountant", "Management Accountant") },
    @{"Name" = "Administration"; Positions = @("Administration Manager", "Administrator", "Administration Assistant", "Administration Coordinator") },
    @{"Name" = "Business Development"; Positions = @("Business Development Manager", "Business Development Strategist", "Business Development Consultant") },
    @{"Name" = "Cloud Services"; Positions = @("Cloud Services Manager", "Cloud Engineer", "Cloud Architect", "Cloud Consultant") },
    @{"Name" = "Community Relations"; Positions = @("Community Relations Coordinator", "Community Relations Officer") },
    @{"Name" = "Compliance"; Positions = @("Compliance Officer", "Risk Analyst", "Auditor") },
    @{"Name" = "Consulting"; Positions = @("Consulting Manager", "Consultant") },
    @{"Name" = "Contracts"; Positions = @("Contracts Manager", "Contracts Coordinator", "Contracts Clerk") },
    @{"Name" = "Corporate Development"; Positions = @("Corporate Development Leader", "Corporate Development Strategist") },   
    @{"Name" = "C-Suite"; Positions = @("CIO", "CEO", "CFO", "CPO", "COO", "CISO", "CDPO", "CTO") }, 
    @{"Name" = "Customer Support"; Positions = @("Support Specialist", "Customer Service Rep", "Technical Support") },
    @{"Name" = "Data Science"; Positions = @("Data Science Manager", "Data Scientist", "Data Analyst", "Data Engineer") },
    @{"Name" = "Design"; Positions = @("Design Manager", "UX Designer", "Design Engineer", "Tester") },
    @{"Name" = "DevOps"; Positions = @("DevOps Engineer", "DevOps Specialist") },
    @{"Name" = "Engineering"; Positions = @("Engineering Manager", "Engineer", "Data Scientist", "Draughtsperson", "Design Engineer") },
    @{"Name" = "Event Management"; Positions = @("Event Coordinator", "Event Management Manager") },
    @{"Name" = "Facilities"; Positions = @("Facilities Manager", "Facilities Engineer", "Facilities Technician") },
    @{"Name" = "Field Services"; Positions = @("Field Services Manager", "Field Technician", "Field Engineer") },
    @{"Name" = "Government Affairs"; Positions = @("Government Affairs Liaison", "Government Relations Officer") },
    @{"Name" = "HSE"; Positions = @("HSE Manager", "Safety Inspector", "Environmental Health Officer", "HSE Advisor", "HSE Analyst") },
    @{"Name" = "Human Resources"; Positions = @("Human Resources Manager", "Payroll", "Business Partner", "HR Coordinator") },
    @{"Name" = "Innovation"; Positions = @("Innovation Strategist", "Innovation Researcher") },
    @{"Name" = "Internal Audit"; Positions = @("Internal Audit Manager", "Auditor", "Compliance Analyst") },
    @{"Name" = "Investor Relations"; Positions = @("Investor Relations Officer", "Communications Strategist") },
    @{"Name" = "IT"; Positions = @("Manager", "Support Tech", "Technician", "Architect", "HelpDesk", "Systems Admin", "Service Delivery", "Network Admin", "Server Admin", "Customer Success") },
    @{"Name" = "Legal"; Positions = @("Legal Manager", "Legal Advisor", "Paralegal", "Legal Counsel") },
    @{"Name" = "Learning & Development"; Positions = @("Learning & Development Manager", "L&D Trainer") },
    @{"Name" = "Logistics"; Positions = @("Logistics Coordinator", "Logistics Manager") },
    @{"Name" = "Marketing"; Positions = @("Marketing Manager", "Marketing Coordinator", "Marketing Assistant", "Marketing Specialist") },
    @{"Name" = "Medical Affairs"; Positions = @("Medical Officer", "Compliance") },
    @{"Name" = "Operations"; Positions = @("Operations Manager", "Operations Analyst") },
    @{"Name" = "Payroll"; Positions = @("Payroll Officer", "Payroll Analyst") },
    @{"Name" = "Planning"; Positions = @("Planning Manager", "Planning Engineer", "Planning Project Manager") },
    @{"Name" = "Product Management"; Positions = @("Product Management Manager", "Product Owner") },
    @{"Name" = "Procurement"; Positions = @("Procurement Manager", "Procurement Officer", "Buyer") },
    @{"Name" = "Project Management"; Positions = @("Project Management Manager", "Project Engineer") },
    @{"Name" = "Public Relations"; Positions = @("Public Relations Manager", "PR", "Communications Officer") },
    @{"Name" = "Publishing"; Positions = @("Publishing Manager", "Editor", "Content Coordinator") },
    @{"Name" = "Purchasing"; Positions = @("Purchasing Manager", "Purchasing Coordinator", "Buyer") },
    @{"Name" = "QA"; Positions = @("QA Manager", "QA Engineer", "QA Analyst") },
    @{"Name" = "Quality Control"; Positions = @("Quality Control Manager", "QC Inspector", "Quality Assurance Officer") },
    @{"Name" = "Recruiting"; Positions = @("Recruiting Manager", "Recruiter", "Talent Scout") },
    @{"Name" = "R&D"; Positions = @("R&D Manager", "Researcher", "Developer") },
    @{"Name" = "Risk Management"; Positions = @("Risk Management Manager", "Risk Analyst", "Compliance Officer") },
    @{"Name" = "Sales"; Positions = @("Sales Manager", "Sales Representative", "Sales Consultant") },
    @{"Name" = "Security"; Positions = @("Security Manager", "Security Officer", "Security Analyst") },
    @{"Name" = "Strategy"; Positions = @("Strategy Manager", "Strategy Analyst", "Strategy Consultant") },
    @{"Name" = "Systems Administration"; Positions = @("Systems Administration Manager", "SysAdmin", "Systems Engineer") },
    @{"Name" = "Talent Acquisition"; Positions = @("Talent Acquisition Manager", "Recruiter") },
    @{"Name" = "Technical Support"; Positions = @("Technical Support Manager", "Support Technician", "Helpdesk Analyst") },
    @{"Name" = "Training"; Positions = @("Training Manager", "Trainer", "Training Coordinator") },
    @{"Name" = "Workplace Services"; Positions = @("Workplace Services Manager", "Workplace Services Coordinator") }
)

#used for job titles i.e. design engineer IV
$departmentsJobLevels = @("I", "II", "III", "IV", "V")

#used for creating groups and group members
$enterpriseApps = @(
    @{ID = "BCKP"; Name = "Backup"; Description = "Backup Solutions" }
    @{ID = "COLL"; Name = "Collaboration"; Description = "Collaboration" }
    @{ID = "DBMS"; Name = "Database"; Description = "Database" }
    @{ID = "DHCP"; Name = "DHCP"; Description = "DHCP" }
    @{ID = "EPMP"; Name = "Endpoint Management"; Description = "Endpoint Management" }
    @{ID = "ENG"; Name = "Engineering Systems"; Description = "Engineering Systems" }
    @{ID = "ERP"; Name = "Enterprise Resource Planning"; Description = "Enterprise Resource Planning" }
    @{ID = "HV"; Name = "Hyper-V"; Description = "Hyper-V" }    
    @{ID = "MAIL"; Name = "Email"; Description = "Email" }
    @{ID = "FSRV"; Name = "File Server"; Description = "File Server" }
    @{ID = "HRMS"; Name = "HRMS"; Description = "HRMS" }
    @{ID = "LNX"; Name = "Linux"; Description = "Linux" }
    @{ID = "MON"; Name = "Monitoring"; Description = "Monitoring" }
    @{ID = "PRNT"; Name = "Print"; Description = "Print" }
    @{ID = "RPT"; Name = "Reporting"; Description = "Reporting" }
    @{ID = "SPS"; Name = "SharePoint"; Description = "SharePoint" }
    @{ID = "VDI"; Name = "Virtual Desktop"; Description = "Virtual Desktop" }
    @{ID = "VMWR"; Name = "VMware"; Description = "VMware" }
    @{ID = "WEB"; Name = "Webserver"; Description = "Webserver" }
)

#environments
$enterpriseAppsEnvironments = @("DEV", "QA", "PRD")

#osVersions
$osVersionsWindows = @("Windows Server 2016", "Windows Server 2019", "Windows Server 2022", "Windows Server 2025")
$osVersionsLinux = @("Ubuntu 22.04", "RHEL 9")

#SPNs for Kerberoasting either set by Rogue or Domain Admin
$servicePrincipalNames = @('CIFS', 'HOST', 'HTTP', 'MSSQlSvc', 'TERMSRV', 'W3SVC', 'WSMAN')

#groups the pam account will add employees to, uncomment to use them all
$confidentialGroups = @(
    @{ID = "1"; Name = "TLP - Red"; Description = "Restricted sharing - highly sensitive data" },
    @{ID = "2"; Name = "TLP - Amber"; Description = "Limited sharing - need-to-know basis" },
    @{ID = "3"; Name = "TLP - Green"; Description = "Community sharing - trusted group only" },
    @{ID = "4"; Name = "TLP - Clear"; Description = "Unrestricted sharing - public" }
    #@{ID="5"; Name="SOX - Controlled"; Description="SOX compliance - financial reporting controls"},
    #@{ID="6"; Name="SOX - Financial-Data"; Description="SOX compliance - access to financial data"},
    #@{ID="7"; Name="SOX - Audit"; Description="SOX compliance - audit and monitoring"},
    #@{ID="8"; Name="GDPR - Restricted"; Description="GDPR compliance - restricted EU personal data"},
    #@{ID="9"; Name="GDPR - Subject-Access"; Description="GDPR compliance - subject data access"},
    #@{ID="10"; Name="GDPR - Data-Processor"; Description="GDPR compliance - data processor access"},
    #@{ID="11"; Name="HIPAA - PHI - Access"; Description="HIPAA compliance - protected health info"},
    #@{ID="12"; Name="HIPAA - Restricted"; Description="HIPAA compliance - restricted health data"},
    #@{ID="13"; Name="HIPAA - Audit"; Description="HIPAA compliance - audit and monitoring"},
    #@{ID="14"; Name="PCI - Cardholder-Data"; Description="PCI DSS - access to cardholder data"},
    #@{ID="15"; Name="PCI - Restricted"; Description="PCI DSS - restricted systems/data"},
    #@{ID="16"; Name="PCI - Audit"; Description="PCI DSS - audit and monitoring"}
)

#ou locations - possibly overkill
$ouConfidential = ($baseOUs | Where-Object { $_.Code -eq 'defConfidential' }).DN
$ouDepartments = ($baseOUs | Where-Object { $_.Code -eq 'defDepartments' }).DN
$ouEmployees = ($baseOUs | Where-Object { ($_.Code -eq 'defEmployees') }).DN
$ouEmployeesExpired = ($baseOUs | Where-Object { ($_.Code -eq 'defEmployeesExpired') }).DN
$ouEmployeesQuarantined = ($baseOUs | Where-Object { ($_.Code -eq 'defEmployeesQuarantined') }).DN
$ouEmployeesVIP = ($baseOUs | Where-Object { $_.Code -eq 'defEmployeesVips' }).DN
$ouGroups = ($baseOUs | Where-Object { $_.Code -eq 'defGroups' }).DN
$ouGroupsExpired = ($baseOUs | Where-Object { ($_.Code -eq 'defGroupsExpired') }).DN
$ouGroupsQuarantined = ($baseOUs | Where-Object { ($_.Code -eq 'defGroupsQuarantined') }).DN
$ouServers = ($baseOUs | Where-Object { ($_.Code -eq 'defServers') }).DN
$ouServersExpired = ($baseOUs | Where-Object { ($_.Code -eq 'defServersExpired') }).DN
$ouServersQuarantined = ($baseOUs | Where-Object { ($_.Code -eq 'defServersQuarantined') }).DN
$ouWorkstations = ($baseOUs | Where-Object { ($_.Code -eq 'defWorkstations') }).DN
$ouWorkstationsExpired = ($baseOUs | Where-Object { ($_.Code -eq 'defWorkstationsExpired') }).DN
$ouWorkstationsQuarantined = ($baseOUs | Where-Object { ($_.Code -eq 'defWorkstationsQuarantined') }).DN
$ouQuarantine = ($baseOUs | Where-Object { $_.Code -eq 'defQuarantine' }).DN

#new computers and users
$ouNewComputers = ($baseOUs | Where-Object { ($_.Code -eq 'defNewComputer') }).DN
$ouNewUsers = ($baseOUs | Where-Object { ($_.Code -eq 'defNewUser') }).DN

#gMSA OUs
$ouGMSA = "CN=Managed Service Accounts,$domainDN"
$ouGMSATierGroup = ($tieringOUs | Where-Object { ($_.Code -eq 'tierGroupsGMSA') }).DN

#tierAccountsAdmin
$ouTieringServiceAccounts = ($tieringOUs | Where-Object { ($_.Code -eq 'tierAccountsService') }).DN
$ouTieringTestAccounts = ($tieringOUs | Where-Object { ($_.Code -eq 'tierAccountsTest') }).DN

#tiering OUs
$ouCapabilityGroup = "OU=Capability,OU=Groups,OU=Tier0,$baseOUAdmin"
$ouGroupPolicyFilterGroup = "OU=GroupPolicy,OU=Groups,OU=Tier0,$baseOUAdmin"
$ouPasswordPolicyGroup = "OU=Password Policy,OU=Groups,OU=Tier0,$baseOUAdmin"
$ouRestrictionGroup = "OU=Restriction,OU=Groups,OU=Tier0,$baseOUAdmin"
$ouRoleGroup = "OU=Role,OU=Groups,OU=Tier0,$baseOUAdmin" 

#departments
if ($null -ne $maxDepartments) {
    $selectedDepartments = $departments | Get-Random -Count $maxDepartments
    #always need the csuite and IT
    if (-not ($selectedDepartments.Name -contains "C-Suite")) {
        $cSuiteDept = $Departments | Where-Object { $_.Name -eq "C-Suite" }
        $selectedDepartments += $cSuiteDept
    }

    if (-not ($selectedDepartments.Name -contains "IT")) {
        $itDepartments = $Departments | Where-Object { $_.Name -eq "IT" }
        $selectedDepartments += $itDepartments
    }
}
else {
    $selectedDepartments = $departments
}


if ($null -ne $maxEnterpriseApps) {
    $selectedEnterpriseApps = $enterpriseApps | Get-Random -Count $maxEnterpriseApps
}
else {
    $selectedEnterpriseApps = $enterpriseApps
}



Write-Host "--------------------------------------------------------------"
Write-Host "--create base AD structure------------------------------------" -ForegroundColor Cyan
Write-Host "--------------------------------------------------------------"
Write-Host "+ creating base AD OU structure"

Confirm-BaseOUs

Write-Host "--------------------------------------------------------------"
Write-Host "--create basic tiering AD structure---------------------------" -ForegroundColor Cyan
Write-Host "--------------------------------------------------------------"

Write-Host "+ creating tiering structure"
Confirm-TieringOUs

Write-Host "+ creating and verifying capability groups"
Confirm-CapabilityGroups

Write-Host "+ creating and verifying group policy filter groups"
Confirm-GroupPolicyFilterGroups

Write-Host "+ creating and verifying password policy groups"
Confirm-PasswordPolicyGroups

Write-Host "+ creating and verifying password policies"
Confirm-PasswordPolicies

Write-Host "+ creating and verifying restriction groups"
Confirm-RestrictionGroups

Write-Host "+ creating and verifying role groups"
Confirm-RoleGroups

Write-Host "* permission delegation not yet implemented" -ForegroundColor Yellow

Write-Host "--------------------------------------------------------------"
Write-Host "--configure AD - recyclebin - root key - redircmp - redirusr--" -ForegroundColor Cyan
Write-Host "--------------------------------------------------------------"

if ($implementADConfigurationChanges -eq $false) {
    Write-Host "+ skipping AD configurations (recycle bin, redircmp, redirusr, KDSRootKey)"
}
if ($implementADConfigurationChanges -eq $true) {
    Write-Host "+ configuring and verifying AD recycle bin"
    Confirm-ADRecycleBin

    Write-Host "+ configuring and verifying KDS root key for GMSAs"
    Confirm-KDSRootKey

    Write-Host "+ configuring redirusr and redircmp to point to new location"
    Confirm-NewComputerUserOU
}


Write-Host "--------------------------------------------------------------"
Write-Host "--create action accounts--------------------------------------" -ForegroundColor Cyan
Write-Host "--------------------------------------------------------------"
Write-Host " + creating and verifying action accounts"
Confirm-ActionAccounts

Write-Host "--------------------------------------------------------------"
Write-Host "--create and permission GMSAs---------------------------------" -ForegroundColor Cyan
Write-Host "--------------------------------------------------------------"
Write-Host "+ creating group managed service accounts gMSAs"
Confirm-GMSAs

Write-Host "--------------------------------------------------------------"
Write-Host "--create service accounts-------------------------------------" -ForegroundColor Cyan
Write-Host "--------------------------------------------------------------"
Write-Host " + creating and verifying service accounts"
Confirm-ServiceAccounts

Write-Host "--------------------------------------------------------------"
Write-Host "--create attack box-------------------------------------------" -ForegroundColor Cyan
Write-Host "--------------------------------------------------------------"
Write-Host " + creating and verifying attack box"
Confirm-AttackBox 

Write-Host "--------------------------------------------------------------"
Write-Host "--create department groups------------------------------------" -ForegroundColor Cyan
Write-Host "--------------------------------------------------------------"
Write-Host "+ creating and verifying department groups"
Confirm-DepartmentGroups

Write-Host "--------------------------------------------------------------"
Write-Host "--create confidential groups----------------------------------" -ForegroundColor Cyan
Write-Host "--------------------------------------------------------------"
Write-Host "+ creating and verifying confidential groups"
Confirm-ConfidentialGroups

Write-Host "--------------------------------------------------------------"
Write-Host "--create basic AD users---------------------------------------" -ForegroundColor Cyan
Write-Host "--------------------------------------------------------------"
Write-Host "+ creating basic users [$maxEmployees]"
1..$maxEmployees | ForEach-Object { New-RealADUser }

Write-Host "--------------------------------------------------------------"
Write-Host "--create c-suite----------------------------------------------" -ForegroundColor Cyan
Write-Host "--------------------------------------------------------------"
Write-Host "+ assigning c-suite roles"
Confirm-CSuite

Write-Host "--------------------------------------------------------------"
Write-Host "--create default workstations---------------------------------" -ForegroundColor Cyan
Write-Host "--------------------------------------------------------------"
Write-Host "+ creating default workstations [$maxWorkstations]"
1..$maxWorkstations | ForEach-Object { New-Workstation }

Write-Host "--------------------------------------------------------------"
Write-Host "--create enterprise applications------------------------------" -ForegroundColor Cyan
Write-Host "--------------------------------------------------------------"
Write-Host "+ creating enterprise applications and servers"
Confirm-EnterpriseApplications

Write-Host "--------------------------------------------------------------"
Write-Host "--configure enterprise app group members----------------------" -ForegroundColor Cyan
Write-Host "--------------------------------------------------------------"
Write-Host "+ configuring enterprise app group members"
Confirm-EnterpriseAppGroupMembers


Write-Host "--------------------------------------------------------------"
Write-Host "--default action account actions------------------------------" -ForegroundColor Cyan
Write-Host "--------------------------------------------------------------"


if ($implementActionAccountChange -eq $false) {
    Write-Host "+ skipping default actions"
}
elseif ($implementActionAccountChange -eq $true) {
    #onboard accounts
    Write-Host "+ svc-onboarding actions"
    Write-Host "  + creating user accounts"
    1..$maxOnboardingActions | ForEach-Object { Invoke-ServiceAccountAction -serviceAccount svc-onboarding }
    #Write-Host "  + creating user accounts complete"

    #desktop actions
    Write-Host "+ desktop admin actions"

    Write-Host "  + creating user accounts"
    1..(10 * $envSizeFactor) | ForEach-Object { Invoke-DesktopAction -desktopAction userNew }
    #Write-Host "  + creating user accounts complete"

    Write-Host "  + creating computer accounts"
    1..(10 * $envSizeFactor) | ForEach-Object { Invoke-DesktopAction -desktopAction computerNew }
    #Write-Host "  + creating computer accounts complete"

    Write-Host "  + updating department groups"
    1..(10 * $envSizeFactor) | ForEach-Object { Invoke-DesktopAction -desktopAction updateDepartmentGroup }
    #Write-Host "  + updating department groups complete"

    Write-Host "    + disabling computer accounts"
    1..(5 * $envSizeFactor) | ForEach-Object { Invoke-DesktopAction -desktopAction computerDisable }
    #Write-Host "    + disabling user accounts complete"
        
    Write-Host "    + deleting computer accounts"
    1..(2 * $envSizeFactor) | ForEach-Object { Invoke-DesktopAction -desktopAction computerDelete }
    #Write-Host "    + deleting computer accounts complete"

    #helpdesk actions
    Write-Host "  + helpdesk admin actions"

    Write-Host "    + disabling user accounts"
    1..(15 * $envSizeFactor) | ForEach-Object { Invoke-HelpdeskAction -helpdeskAction userDisable }
    #Write-Host "    + disabling user accounts complete"

    Write-Host "    + enabling user accounts"
    1..(5 * $envSizeFactor) | ForEach-Object { Invoke-HelpdeskAction -helpdeskAction userEnable }
    #Write-Host "    + enabling user accounts complete"

    Write-Host "    + disabling computer accounts"
    1..(5 * $envSizeFactor) | ForEach-Object { Invoke-HelpdeskAction -helpdeskAction computerDisable }
    #Write-Host "    + disabling computer accounts complete"

    Write-Host "    + enabling computer accounts"
    1..(2 * $envSizeFactor) | ForEach-Object { Invoke-HelpdeskAction -helpdeskAction computerEnable }
    #Write-Host "    + enabling computer accounts complete"

    Write-Host "    + setting change password at next logon"
    1..(4 * $envSizeFactor) | ForEach-Object { Invoke-HelpdeskAction -helpdeskAction passwordAtNextLogon }
    #Write-Host "    + setting change password at next logon complete"

    Write-Host "    + resetting passwords"
    1..(3 * $envSizeFactor) | ForEach-Object { Invoke-HelpdeskAction -helpdeskAction passwordReset }
    #Write-Host "    + resetting passwords complete"

    Write-Host "    + updating user descriptions"
    1..(2 * $envSizeFactor) | ForEach-Object { Invoke-HelpdeskAction -helpdeskAction userUpdateDescription }
    #Write-Host "    + updating user descriptions complete"

    Write-Host "    + resetting password"
    1..(2 * $envSizeFactor) | ForEach-Object { Invoke-HelpdeskAction -helpdeskAction userUpdateDescription }
    #Write-Host "    + resetting password"

    #server actions
    Write-Host "+ server admin actions"
    Write-Host "    + creating server computer objects"
    1..10 | ForEach-Object { Invoke-ServerAction -serverAction computerNew }
    #Write-Host "    + creating server computer objects complete"

    Write-Host "    + creating server groups"
    1..10 | ForEach-Object { Invoke-ServerAction -serverAction groupNew } 
    #Write-Host "    + creating server groups complete"

    Write-Host "    + updating server group members"
    1..10 | ForEach-Object { Invoke-ServerAction -serverAction groupNewMember }
    #Write-Host "    + updating server group members complete"

    Write-Host "    + disabling server computer accounts"
    1..5 | ForEach-Object { Invoke-ServerAction -serverAction computerDisable }
    #Write-Host "    + disabling server computer accounts complete"

    Write-Host "    + deleting server computer accounts"
    1..2 | ForEach-Object { Invoke-ServerAction -serverAction computerDelete }
    #Write-Host "    + deleting server computer accounts complete"

    Write-Host "    + enabling server computer accounts"
    1..10 | ForEach-Object { Invoke-ServerAction -serverAction computerEnable }
    #Write-Host "    + enabling server computer accounts complete"
    
    #network admin 
    Write-Host "  + network admin actions"

    Write-Host "    + creating DNS records"
    Write-Host "      ~ not currently configured" -ForegroundColor Yellow
    #1..20| ForEach-Object { Invoke-NetworkAdminAction dnsRecordAdd }
    #Write-Host "    + creating DNS records complete"

    Write-Host "    + deleting DNS records"
    Write-Host "      ~ not currently configured" -ForegroundColor Yellow
    #Invoke-NetworkAdminAction dnsRecordAdd
    #Write-Host "    + deleting DNS records complete"
      
    #disabled until i figure out the invoke-command issue
    Write-Host "  + domain admin actions"    
    Write-Host "    + creating DNS records"
    1..2 | ForEach-Object { Invoke-DomainAdminAction dnsRecordAdd }
    #Write-Host "    + creating DNS records complete"

    Write-Host "    + creating new GPO"
    1..2 | ForEach-Object { Invoke-DomainAdminAction gpoNew }
    #Write-Host "    + creating new GPO complete"

    #Write-Host "    + creating new GPO Link"
    1..2 | ForEach-Object { Invoke-DomainAdminAction gpoLink }
    #Write-Host "    + creating new GPO Link complete"

    #Write-Host "    + removing GPO Link"
    Invoke-DomainAdminAction gpoLinkRemove
    #Write-Host "    + removing GPO Link complete"

    Write-Host "    + creating new subnet"
    1..2 | ForEach-Object { Invoke-DomainAdminAction newSubnet }
    #Write-Host "    + creating new subnet complete"

    Write-Host "    + set SPNs on computer accounts"
    Invoke-DomainAdminAction setServerSPN
    #Write-Host "    + set SPNs on computer accounts complete"

    Write-Host "    + deleting DNS records"
    Invoke-DomainAdminAction dnsRecordDelete
    #Write-Host "    + deleting DNS records complete"

    #offboarding
    Write-Host "+ svc-offboarding actions"
    Write-Host "  + offboarding user accounts"
    1..$maxOffboardingActions | ForEach-Object { Invoke-ServiceAccountAction -serviceAccount svc-offboarding }
    #Write-Host "  + offboarding user accounts complete"

    #callmanager
    Write-Host "+ svc-callmanager actions"
    Write-Host "  + updating ip phone field on user accounts"
    1..(20 * $envSizeFactor) | ForEach-Object { Invoke-ServiceAccountAction -serviceAccount svc-callmanager }
    #Write-Host "  + updating ip phone field on user accounts complete"

    #pam accounts
    Write-Host "+ PAM account actions"
    Write-Host "  + running PAM actions"
    1..(5 * $envSizeFactor) | ForEach-Object { Invoke-ServiceAccountAction -serviceAccount svc-pam }
    #Write-Host "+ PAM account actions complete"
}

Write-Host "--------------------------------------------------------------"
Write-Host "--quarantining objects----------------------------------------" -ForegroundColor Cyan
Write-Host "--------------------------------------------------------------"

if ($quarantineObjects -eq $false) {
    Write-Host "+ skipping quarantine"
}
elseif ($quarantineObjects -eq $true) {
    Write-Host "+ quarantine objects"
    Write-Host "  + moving objects to quarantine"
    Move-ObjectsToQuarantine
}

Write-Host "--------------------------------------------------------------"
Write-Host "--implementing misconfigurations------------------------------" -ForegroundColor Cyan
Write-Host "--------------------------------------------------------------"   

if ($implementMisconfigurations -eq $false) {
    Write-Host "+ skipping misconfigurations"
}
elseif ($implementMisconfigurations -eq $true) {

    Write-Host " + adding computer account to account operators group"
    Add-ComputerToOperatorGroup

    Write-Host " + adding SPN to privileged account"
    Add-SPNToPrivilegedAccount

    Write-Host "  + adding standard account to domain admins group"
    Add-StandardAccountToDomainAdmin

    Write-Host "  + adding standard account to cert publishers"
    Add-AccountToCertPublishers

    Write-host "  + adding standard account to operator group"
    Add-StandardAccountToOperatorGroup

    Write-host "  + adding standard account to distributed coms users"
    Add-StandardAccountToDistributedComUsers

    Write-host "  + adding standard account to performance log users"
    Add-StandardAccountToDistributedComUsers

    Write-Host " + adding standard account to protected users"
    Add-StandardAccountToPerformanceLogUsers

    Write-Host "  + creating new GPO and linking to the domain and domain controllers"
    New-GPOAndLinkToDomainAndDCs

    Write-Host "  + creating new server with legacy OS"
    1..5 | ForEach-Object { New-ServerWithLegacyOS }

    Write-Host "  + configuring anonymous access"
    Confirm-AnonymousADAccess

    Write-Host "  + setting account to support ASREP roasting"
    1..(1 * $envSizeFactor) | ForEach-Object { Set-ASREPRoastingOnAccount }

    Write-Host "  + setting account to support DES encryption"
    Invoke-DesktopAction -desktopAction userNewDesEncryption

    Write-Host "  + setting account to support Password not required"
    1..(1 * $envSizeFactor) | ForEach-Object { Invoke-DesktopAction -desktopAction userNewPasswordNotRequired }

    Write-Host "  + setting account to support reversible encryption"
    Invoke-DesktopAction -desktopAction userNewReversibleEncryption

    Write-Host "  + setting account to mimic abnormal password refresh"
    Invoke-HelpdeskAction -helpdeskAction passwordAbnormalRefresh

    Write-Host "  + seting adminCount to 1 on standard account"
    Set-AdminCount

    Write-Host "  + setting adminsdholder inheritence"
    Set-AdminSDHolderDelegation

    Write-Host "  + setting adminsdholder permissions"
    Set-PermissionsOnAdminSDHolder

    Write-Host "  + setting constrained delegation to DC"
    Set-ConstrainedDelegationToDC

    Write-Host "  + setting constrained delegation to DC with Protocol Transition"
    Set-ConstrainedDelegationToDCWithProtrocolTransition

    Write-Host "  + setting owner on DC to standard user"
    Set-DCOwner

    Write-Host "  + granting dcsync rights to IT admins"
    Set-DCSyncRightsToIT

    Write-Host "  + setting DNS to support secure and unsecure updates"
    Set-DNSUpdatesToUnsecure

    Write-host "  + granting DS-Install-Replica extended right to standard user"
    Set-DSInstallReplicaRights

    Write-host "  + granting full control on domain controller to standard user"
    Set-FullControlOnDC

    Write-Host "  + granting full control on KRBTGT"
    Set-FullControlOnKrbtg

    Write-Host "  + setting group type of FGPP"
    Set-FGPPGroupToWrongType

    Write-Host "  + granting GPO link permissions"
    Set-GPOLinkDelegation

    Write-Host "  + granting GPO permissions to ITAdmins"
    Set-GPORightsToITAdmins

    Write-Host "  + setting guest account status"
    Set-GuestAccountToEnabled

    Write-Host "  + setting krbtgt constrained delegation"
    Set-KrbtgtConstrainedDelegation

    Write-Host "  + setting krbtgt resource based constrained delegation"
    Set-KrbtgtResourceBasedConstrainedDelegation

    Write-Host "  + setting low encryption on computer account"
    Set-LowEncryptionOnComputer

    Write-Host "  + setting low encryption on user account"
    1..(1 * $envSizeFactor) | ForEach-Object { Set-LowEncryptionOnUsers }

    Write-Host "  + setting Mimikatz DCShadow SPN on computer object"
    Set-MimikatzSPN

    Write-Host "  + setting resource based constrained delegation to DC"
    Set-ResourceBasedConstrainedDelegationDomainController

    Write-Host "  + setting primary groupID of user"
    Write-Host "    ~ not enabled yet" -ForegroundColor Yellow
    #Set-PrimaryGroupID

    Write-Host "  + setting privileged account to disabled"
    Set-PrivilegedAccountToDisabled

    Write-Host "  + setting unconstrained delegation"
    Set-UnconstrainedDelegationOnComputer

    Write-Host "  + setting userPassword on user account"
    1..(1 * $envSizeFactor) | ForEach-Object { Set-userPasswordAttribute }

    Write-Host "  + SMB 1 enabled"
    Confirm-SMB1

    Write-Host "  + SMB signing disabled"
    Confirm-SMBSigning
}

Write-Host "=============================================================="
Write-Host "+ logfile:  $fLogFile"
Write-Host "--------------------------------------------------------------"
Write-Host "+ domain:   $domainSuffix"
Write-Host "+ password: $passwordDefault"
Write-Host "--------------------------------------------------------------"
Write-Host "=============================================================="
Write-Host "=========================COMPLETE============================="
Write-Host "=============================================================="


Stop-Transcript | Out-Null

