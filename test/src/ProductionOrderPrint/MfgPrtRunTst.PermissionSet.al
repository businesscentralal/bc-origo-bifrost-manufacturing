namespace Origo.Bifrost.Manufacturing.Test;

/// <summary>Issue 27: lets a lowered user run the test itself. Grants no Bifrost Manufacturing object, no Microsoft table and no report.</summary>
permissionset 97600 "Mfg PrtRun Tst ori"
{
    Assignable = true;
    Caption = 'Mfg print test run', Locked = true;
    IncludedPermissionSets = "Mfg Platform Tst ori";
    Permissions = codeunit "Mfg Print Perm Tests ori" = X,
                  codeunit "Mfg Print Tests ori" = X,
                  codeunit "Mfg Print Fixture ori" = X,
                  codeunit "Mfg Print Capture ori" = X,
                  codeunit "Mfg Test Data ori" = X,
                  table "Mfg Print MCP Fixture ori" = X,
                  tabledata "Mfg Print MCP Fixture ori" = RIMD;
}
