namespace Origo.Bifrost.Manufacturing.Test;

using Microsoft.Manufacturing.Document;

/// <summary>Grants only line read access to isolate the CheckFinish component permission check.</summary>
permissionset 97679 "Mfg Line Read ori"
{
    Assignable = true;
    Caption = 'Mfg line read test', Locked = true;
    Permissions = tabledata "Prod. Order Line" = R;
}
