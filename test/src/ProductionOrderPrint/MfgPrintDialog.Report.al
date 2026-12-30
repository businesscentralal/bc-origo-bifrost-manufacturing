namespace Origo.Bifrost.Manufacturing.Test;

using Microsoft.Manufacturing.Document;

/// <summary>Issue 27 test report: asks the user a question.</summary>
report 97605 "Mfg Print Dialog Tst ori"
{
    Caption = 'Mfg Print Dialog Tst ori', Locked = true;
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
                if not Confirm('X27-DIALOG') then
                    CurrReport.Skip();
            end;
        }
    }

    rendering
    {
        layout(TestLayout)
        {
            Type = RDLC;
            LayoutFile = 'layouts/MfgPrintDialog.rdlc';
        }
    }
}
