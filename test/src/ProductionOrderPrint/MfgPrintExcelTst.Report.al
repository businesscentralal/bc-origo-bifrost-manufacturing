namespace Origo.Bifrost.Manufacturing.Test;

using Microsoft.Manufacturing.Document;

/// <summary>Issue 27 test report: has only an Excel layout.</summary>
report 97602 "Mfg Print Excel Tst ori"
{
    Caption = 'Mfg Print Excel Tst ori', Locked = true;
    UsageCategory = None;
    DefaultRenderingLayout = TestLayout;

    dataset
    {
        dataitem(ProductionOrder; "Production Order")
        {
            column(No_; "No.")
            {
            }
        }
    }

    rendering
    {
        layout(TestLayout)
        {
            Type = Excel;
            LayoutFile = 'layouts/MfgPrintExcel.xlsx';
        }
    }
}
