namespace Origo.Bifrost.Manufacturing.Test;

using Microsoft.Manufacturing.Capacity;
using Microsoft.Manufacturing.MachineCenter;
using Microsoft.Manufacturing.WorkCenter;
using Microsoft.Manufacturing.Document;
using Microsoft.Manufacturing.Routing;
using Microsoft.Manufacturing.Setup;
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
                  codeunit "Mfg Capacity Contract ori" = X,
                  codeunit "Mfg Capacity Calc Impl ori" = X,
                  codeunit "Mfg Capacity Calc Proc ori" = X,
                  codeunit "Mfg Capacity Calc Contract ori" = X,
                  codeunit "Mfg Capacity Calc Tests ori" = X,
                  tabledata "Calendar Entry" = RIMD,
                  tabledata "Calendar Absence Entry" = RIMD,
                  tabledata "Work Center" = RIMD,
                  tabledata "Machine Center" = RIMD,
                  tabledata "Shop Calendar" = RIMD,
                  tabledata "Shop Calendar Working Days" = RIMD,
                  tabledata "Shop Calendar Holiday" = RIMD,
                  tabledata "Work Shift" = RIMD,
                  tabledata "Work Center Group" = RIMD,
                  report "Calculate Work Center Calendar" = X,
                  report "Calc. Machine Center Calendar" = X;
}
