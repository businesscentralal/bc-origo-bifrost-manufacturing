namespace Origo.Bifrost.Manufacturing.Test;

using Microsoft.Inventory.Item;

/// <summary>Issue 27 test report: starts from items and has no production order data item.</summary>
report 97603 "Mfg Print Item Tst ori"
{
    Caption = 'Mfg Print Item Tst ori', Locked = true;
    UsageCategory = None;
    DefaultRenderingLayout = TestLayout;

    dataset
    {
        dataitem(Item; Item)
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
            Type = RDLC;
            LayoutFile = 'layouts/MfgPrintItem.rdlc';
        }
    }
}
