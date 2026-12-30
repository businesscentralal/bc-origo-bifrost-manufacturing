namespace Origo.Bifrost.Manufacturing.Test;

using Microsoft.Foundation.Reporting;
using Microsoft.Manufacturing.Document;

/// <summary>Issue 27: a Business Central role that is too small: it can read orders and report selections and run the job card, but not read routing lines.</summary>
permissionset 97601 "Mfg PrtOrd Tst ori"
{
    Assignable = true;
    Caption = 'Mfg print order test', Locked = true;
    Permissions = tabledata "Production Order" = R,
                  tabledata "Report Selections" = R,
                  tabledata "Report Layout Selection" = R,
                  report "Prod. Order - Job Card" = X;
}
