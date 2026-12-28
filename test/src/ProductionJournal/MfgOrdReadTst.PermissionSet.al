namespace Origo.Bifrost.Manufacturing.Test;

using Microsoft.Manufacturing.Document;

/// <summary>Grants native read access to production orders only, so a test can leave out item journal line access.</summary>
permissionset 97695 "Mfg OrdRead Tst ori"
{
    Assignable = true;
    Caption = 'Mfg order read test', Locked = true;
    Permissions = tabledata "Production Order" = R,
                  tabledata "Prod. Order Line" = R,
                  tabledata "Prod. Order Component" = R,
                  tabledata "Prod. Order Routing Line" = R;
}
