namespace Origo.Bifrost.Manufacturing.Test;

using Microsoft.Inventory.Journal;

/// <summary>Grants native edit access to item journal lines only, so a test can leave out production order access.</summary>
permissionset 97696 "Mfg JnlWrite Tst ori"
{
    Assignable = true;
    Caption = 'Mfg journal write test', Locked = true;
    Permissions = tabledata "Item Journal Line" = RIMD;
}
