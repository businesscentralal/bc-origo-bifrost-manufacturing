namespace Origo.Bifrost.Manufacturing.Test;

using Microsoft.Manufacturing.Document;

/// <summary>Issue 27 test report: changes the printed order and commits.</summary>
report 97600 "Mfg Print Commit Tst ori"
{
    Caption = 'Mfg Print Commit Tst ori', Locked = true;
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
            end;
        }
    }

    rendering
    {
        layout(TestLayout)
        {
            Type = RDLC;
            LayoutFile = 'layouts/MfgPrintCommit.rdlc';
        }
    }
}
