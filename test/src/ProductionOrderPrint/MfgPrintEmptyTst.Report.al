namespace Origo.Bifrost.Manufacturing.Test;

using Microsoft.Manufacturing.Document;

/// <summary>Issue 27 test report: skips every order.</summary>
report 97606 "Mfg Print Empty Tst ori"
{
    Caption = 'Mfg Print Empty Tst ori', Locked = true;
    UsageCategory = None;
    DefaultRenderingLayout = TestLayout;

    dataset
    {
        dataitem(ProductionOrder; "Production Order")
        {
            column(No_; "No.")
            {
            }

            trigger OnAfterGetRecord()
            begin
                CurrReport.Skip();
            end;
        }
    }

    rendering
    {
        layout(TestLayout)
        {
            Type = RDLC;
            LayoutFile = 'layouts/MfgPrintEmpty.rdlc';
        }
    }
}
