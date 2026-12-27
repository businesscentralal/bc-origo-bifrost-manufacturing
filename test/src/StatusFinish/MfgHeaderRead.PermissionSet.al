namespace Origo.Bifrost.Manufacturing.Test;

using Microsoft.Manufacturing.Document;

/// <summary>Grants only header read access to isolate the CheckFinish line and component permission checks.</summary>
permissionset 97678 "Mfg Header Read ori"
{
    Assignable = true;
    Caption = 'Mfg header read test', Locked = true;
    Permissions = tabledata "Production Order" = R;
}
