# How to Disable Apple Intelligence Features on Mac

DebloatCore's MobileConfig Studio creates a configuration profile for selected Apple Intelligence restrictions. Each restriction depends on the installed macOS version, the Mac and how the profile is deployed.

1. Open **Apple Intelligence** or **MobileConfig Studio** in DebloatCore.
2. Select the available features you want to restrict, such as Writing Tools or Genmoji.
3. Choose a profile name and identifier. Select **Build and validate**, review the warnings and select **Show XML** to inspect the payloads.
4. Save the `.mobileconfig` file. For settings supported by manual installation, open the file and review the profile in System Settings before installing. For restrictions that require MDM or supervision, follow your organization's deployment procedure.
5. Verify each restriction on the target Mac. For manually installed profiles, use System Settings to remove the profile and lift the restrictions it supplied. For managed deployment, ask your administrator to withdraw the profile.

Validation in DebloatCore checks the file structure. Enforcement needs verification on the target macOS build and deployment channel. The optional download-blocking setting uses an undocumented preference and is experimental. Apple deprecated legacy restrictions such as Writing Tools and Genmoji in macOS 26.4 and directs managed environments to its declarative Intelligence Settings configuration. That declaration is available for supervised macOS enrollment. Physical model removal is pending. [Apple legacy restrictions](https://developer.apple.com/documentation/devicemanagement/restrictions) · [Apple declarative Intelligence Settings](https://developer.apple.com/documentation/devicemanagement/intelligencesettings)

If you installed an earlier profile with download blocking, export it again with the same identifier and replace it in System Settings before updating macOS. New exports use the revised URL from RemoveMacAI to address retries during system updates. [RemoveMacAI v1.3.4](https://github.com/omlahore/RemoveMacAI/releases/tag/v1.3.4)

## Public page metadata

| Field | Copy |
| --- | --- |
| Product | DebloatCore |
| Tagline | Take control of your Mac. |
| SEO title | DebloatCore — macOS Debloat & Apple Intelligence Controls |
| Meta description | Review macOS background services and create configuration profiles to disable selected Apple Intelligence features on your Mac. |
| Editorial keywords | Mac debloater, macOS debloat tool, disable Apple Intelligence on Mac, macOS background services |
