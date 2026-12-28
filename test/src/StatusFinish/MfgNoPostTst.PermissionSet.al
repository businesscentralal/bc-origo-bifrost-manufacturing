namespace Origo.Bifrost.Manufacturing.Test;

using System.TestLibraries.Utilities;

/// <summary>Grants the status test helpers without the BIFROST MfgPost ori posting token.</summary>
permissionset 97627 "Mfg NoPost Tst ori"
{
    Assignable = true;
    Caption = 'Mfg no posting test', Locked = true;
    IncludedPermissionSets = "Mfg NoGrant Tst ori";
    Permissions = table "Mfg Reverse MCP Fixture ori" = X,
                  tabledata "Mfg Reverse MCP Fixture ori" = RIMD, codeunit "Mfg Reverse Perm Tests ori" = X,
                  codeunit "Mfg Reverse Test Lib ori" = X,
                  codeunit "Mfg Reopen Fixture ori" = X,
                  codeunit "Mfg Test Register Cleanup ori" = X, table "Mfg Reopen MCP Fixture ori" = X,
                  tabledata "Mfg Reopen MCP Fixture ori" = RIMD,
                  codeunit "Mfg Reopen Perm Tests ori" = X,
                  table "Mfg Demand MCP Fixture ori" = X,
                  tabledata "Mfg Demand MCP Fixture ori" = RIMD,
                  codeunit "Mfg Demand Perm Tests ori" = X,
                  codeunit "Mfg Demand Test Lib ori" = X,
                  codeunit "Mfg Status Test Lib ori" = X,
                  codeunit "Mfg Posting Gate Tests ori" = X,
                  codeunit "Mfg Finish Denied Tests ori" = X,
                  codeunit "Prod Jnl Test Lib ori" = X,
                  codeunit "Prod Jnl Gap Tests ori" = X,
                  codeunit "Library Assert" = X;
}
