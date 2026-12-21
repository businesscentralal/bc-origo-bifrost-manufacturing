namespace Origo.Bifrost.Manufacturing.Test;

using Origo.Bifrost.Manufacturing;
using System.TestLibraries.Utilities;

/// <summary>Grants test execution without the Manufacturing capability token.</summary>
permissionset 97670 "Mfg Cap NoGrant ori"
{
    Assignable = true;
    Caption = 'Capacity permission test', Locked = true;
    IncludedPermissionSets = "Mfg Platform Tst ori";
    Permissions = codeunit "Mfg Capacity Post Impl ori" = X,
                  codeunit "Mfg Capacity Post Request ori" = X,
                  codeunit "Mfg Capacity Post Proc ori" = X,
                  codeunit "Mfg Capacity Post Contract ori" = X,
                  codeunit "Mfg Capacity Post Tests ori" = X,
                   table "Mfg Capacity MCP Fixture ori" = X,
                  tabledata "Mfg Capacity MCP Fixture ori" = RIMD,
                  codeunit "Mfg Capacity Tests ori" = X,
                  codeunit "Mfg Capacity Test Lib ori" = X,
                  codeunit "Mfg Test Data ori" = X,
                  codeunit "Library Assert" = X,
                  codeunit "Mfg Capacity Load Impl ori" = X,
                  codeunit "Mfg Capacity Request ori" = X,
                  codeunit "Mfg Capacity Load Calc ori" = X,
                  codeunit "Mfg Capacity Contract ori" = X;
}
