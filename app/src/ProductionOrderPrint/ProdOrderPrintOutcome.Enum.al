namespace Origo.Bifrost.Manufacturing;

/// <summary>How a production order print run ended. The run itself always ends with an error, because it is rolled back.</summary>
enum 10077455 "Prod Order Print Outcome ori"
{
    Access = Internal;
    Extensible = false;

    /// <summary>Business Central raised an error before the PDF was ready.</summary>
    value(0; Failed)
    {
        Caption = 'Failed', Locked = true;
    }
    /// <summary>The PDF is ready.</summary>
    value(1; Printed)
    {
        Caption = 'Printed', Locked = true;
    }
    /// <summary>The report has no data item the production order filter can act on.</summary>
    value(2; NoOrderDataItem)
    {
        Caption = 'NoOrderDataItem', Locked = true;
    }
    /// <summary>The report has nothing to print for the order.</summary>
    value(3; NothingToPrint)
    {
        Caption = 'NothingToPrint', Locked = true;
    }
    /// <summary>The report has no layout that can give a PDF.</summary>
    value(4; NoPdfLayout)
    {
        Caption = 'NoPdfLayout', Locked = true;
    }
}
