namespace Origo.Bifrost.Manufacturing.Test;

using Microsoft.Manufacturing.Document;

/// <summary>Issue 27 test report: changes the printed order, commits and then fails.</summary>
report 97601 "Mfg Print Fail Tst ori"
{
    Caption = 'Mfg Print Fail Tst ori', Locked = true;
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
            var
                Changed: Record "Production Order";
            begin
                Changed.Get(ProductionOrder.Status, ProductionOrder."No.");
                Changed.Description := 'X27-CHANGED';
                Changed.Modify(false);
                Commit();
                Error('X27-RENDER-FAILED');
            end;
        }
    }

    rendering
    {
        layout(TestLayout)
        {
            Type = RDLC;
            LayoutFile = 'layouts/MfgPrintFail.rdlc';
        }
    }
}
