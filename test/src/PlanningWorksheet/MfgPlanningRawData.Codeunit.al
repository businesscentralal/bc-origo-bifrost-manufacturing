namespace Origo.Bifrost.Manufacturing.Test;

using Microsoft.Finance.GeneralLedger.Account;
using Microsoft.Finance.GeneralLedger.Setup;
using Microsoft.Finance.VAT.Setup;
using Microsoft.Foundation.NoSeries;
using Microsoft.Foundation.UOM;
using Microsoft.Inventory.Item;
using Microsoft.Inventory.Location;
using Microsoft.Inventory.Posting;
using Microsoft.Manufacturing.Capacity;
using Microsoft.Manufacturing.ProductionBOM;
using Microsoft.Manufacturing.Routing;
using Microsoft.Manufacturing.Setup;
using Microsoft.Manufacturing.WorkCenter;
using Microsoft.Sales.Customer;
using Microsoft.Sales.Document;
using System.TestLibraries.Utilities;

/// <summary>Builds and removes planning fixtures without selecting existing items, customers, posting groups, routing or calendars.</summary>
codeunit 97691 "Mfg Planning RawData ori"
{
    /// <summary>Creates a fully owned purchased or manufactured item with its own accounting setup and unit.</summary>
    procedure CreateItem(var Item: Record Item; Manufactured: Boolean)
    var
        Component: Record Item;
        Owner: Code[10];
    begin
        Owner := CopyStr('X' + DelChr(Format(CreateGuid(), 0, 4), '=', '-'), 1, 10);
        CreateSetup(Owner);
        InsertItem(Owner, Item, 'P');
        if not Manufactured then
            exit;
        InsertItem(Owner, Component, 'C');
        CreateBOM(Owner, Item, Component);
        CreateRouting(Owner, Item);
        Item.Validate("Replenishment System", Item."Replenishment System"::"Prod. Order");
        Item.Validate("Reordering Policy", Item."Reordering Policy"::Order);
        Item.Validate("Manufacturing Policy", Item."Manufacturing Policy"::"Make-to-Order");
        Item.Validate("Flushing Method", Item."Flushing Method"::"Pick + Manual");
        Item.Modify(true);
    end;

    local procedure CreateSetup(Owner: Code[10])
    var
        Account: Record "G/L Account";
        Bus: Record "Gen. Business Posting Group";
        Prod: Record "Gen. Product Posting Group";
        InventoryGroup: Record "Inventory Posting Group";
        InventorySetup: Record "Inventory Posting Setup";
        GeneralSetup: Record "General Posting Setup";
        VatBus: Record "VAT Business Posting Group";
        VatProd: Record "VAT Product Posting Group";
        VatSetup: Record "VAT Posting Setup";
        CustomerGroup: Record "Customer Posting Group";
        Unit: Record "Unit of Measure";
        Location: Record Location;
    begin
        SetupNumbering(Owner);
        Account.Init();
        Account."No." := Owner;
        Account.Name := Owner;
        Account."Account Type" := Account."Account Type"::Posting;
        Account."Direct Posting" := true;
        Account.Insert(false);
        Track(Owner, Account);
        Bus.Code := Owner;
        Bus.Insert(true);
        Track(Owner, Bus);
        Prod.Code := Owner;
        Prod.Insert(true);
        Track(Owner, Prod);
        InventoryGroup.Code := Owner;
        InventoryGroup.Insert(true);
        Track(Owner, InventoryGroup);
        VatBus.Code := Owner;
        VatBus.Insert(true);
        Track(Owner, VatBus);
        VatProd.Code := Owner;
        VatProd.Insert(true);
        Track(Owner, VatProd);
        VatSetup."VAT Bus. Posting Group" := Owner;
        VatSetup."VAT Prod. Posting Group" := Owner;
        VatSetup."Sales VAT Account" := Owner;
        VatSetup."Purchase VAT Account" := Owner;
        VatSetup.Insert(true);
        Track(Owner, VatSetup);
        GeneralSetup."Gen. Bus. Posting Group" := Owner;
        GeneralSetup."Gen. Prod. Posting Group" := Owner;
        GeneralSetup."Sales Account" := Owner;
        GeneralSetup."Purch. Account" := Owner;
        GeneralSetup.Insert(true);
        Track(Owner, GeneralSetup);
        CustomerGroup.Code := Owner;
        CustomerGroup."Receivables Account" := Owner;
        CustomerGroup.Insert(true);
        Track(Owner, CustomerGroup);
        Unit.Code := Owner;
        Unit.Description := Owner;
        Unit.Insert(true);
        Track(Owner, Unit);
        Location.Code := Owner;
        Location.Name := Owner;
        Location.Insert(true);
        Track(Owner, Location);
        InventorySetup."Location Code" := Owner;
        InventorySetup."Invt. Posting Group Code" := Owner;
        InventorySetup."Inventory Account" := Owner;
        InventorySetup.Insert(true);
        Track(Owner, InventorySetup);
    end;

    local procedure SetupNumbering(Owner: Code[10])
    var
        Setup: Record "Manufacturing Setup";
        Snapshot: Record "Mfg Planning Owned ori";
        Series: Record "No. Series";
        SeriesLine: Record "No. Series Line";
    begin
        if not Setup.Get() then begin
            Setup.Insert(true);
            Track(Owner, Setup);
        end;
        Snapshot.Owner := Owner;
        Snapshot."Restore Setup" := true;
        Snapshot."Old Planned Nos." := Setup."Planned Order Nos.";
        Snapshot."Old Firm Nos." := Setup."Firm Planned Order Nos.";
        Snapshot."Old Released Nos." := Setup."Released Order Nos.";
        Snapshot.Insert();
        Series.Code := Owner;
        Series."Default Nos." := true;
        Series."Manual Nos." := true;
        Series.Insert(true);
        Track(Owner, Series);
        SeriesLine."Series Code" := Owner;
        SeriesLine."Line No." := 10000;
        SeriesLine."Starting No." := Owner + '000001';
        SeriesLine."Ending No." := Owner + '999999';
        SeriesLine."Increment-by No." := 1;
        SeriesLine.Insert(true);
        Track(Owner, SeriesLine);
        Setup."Planned Order Nos." := Owner;
        Setup."Firm Planned Order Nos." := Owner;
        Setup."Released Order Nos." := Owner;
        Setup.Modify(true);
    end;

    local procedure InsertItem(Owner: Code[10]; var Item: Record Item; Suffix: Code[1])
    var
        ItemUnit: Record "Item Unit of Measure";
    begin
        Clear(Item);
        Item."No." := Owner + Suffix;
        Item.Description := Item."No.";
        Item.Insert(false);
        Track(Owner, Item);
        ItemUnit."Item No." := Item."No.";
        ItemUnit.Code := Owner;
        ItemUnit."Qty. per Unit of Measure" := 1;
        ItemUnit.Insert(true);
        Track(Owner, ItemUnit);
        Item.Validate("Base Unit of Measure", Owner);
        Item.Validate("Gen. Prod. Posting Group", Owner);
        Item.Validate("Inventory Posting Group", Owner);
        Item.Validate("VAT Prod. Posting Group", Owner);
        Item.Modify(true);
    end;

    local procedure CreateBOM(Owner: Code[10]; var Item: Record Item; Component: Record Item)
    var
        Header: Record "Production BOM Header";
        Line: Record "Production BOM Line";
    begin
        Header."No." := Owner;
        Header."Unit of Measure Code" := Owner;
        Header.Insert(false);
        Track(Owner, Header);
        Line."Production BOM No." := Owner;
        Line."Line No." := 10000;
        Line.Insert(true);
        Track(Owner, Line);
        Line.Validate(Type, Line.Type::Item);
        Line.Validate("No.", Component."No.");
        Line.Validate("Quantity per", 2);
        Line.Modify(true);
        Header.Validate(Status, Header.Status::Certified);
        Header.Modify(true);
        Item.Validate("Production BOM No.", Owner);
        Item.Modify(true);
    end;

    local procedure CreateRouting(Owner: Code[10]; var Item: Record Item)
    var
        Group: Record "Work Center Group";
        Unit: Record "Capacity Unit of Measure";
        Calendar: Record "Shop Calendar";
        Center: Record "Work Center";
        Header: Record "Routing Header";
        Line: Record "Routing Line";
        Days: Record "Shop Calendar Working Days";
        Shift: Record "Work Shift";
        Manufacturing: Codeunit "Library - Manufacturing";
        DayNo: Integer;
    begin
        Group.Code := Owner;
        Group.Insert(true);
        Track(Owner, Group);
        Unit.Code := Owner;
        Unit.Type := Unit.Type::Minutes;
        Unit.Insert(true);
        Track(Owner, Unit);
        Calendar.Code := Owner;
        Calendar.Insert(true);
        Track(Owner, Calendar);
        Shift.Code := Owner;
        Shift.Insert(true);
        Track(Owner, Shift);
        for DayNo := Days.Day::Monday to Days.Day::Friday do begin
            Manufacturing.CreateShopCalendarWorkingDays(Days, Owner, DayNo, Owner, 080000T, 160000T);
            Track(Owner, Days);
        end;
        Center."No." := Owner;
        Center.Name := Owner;
        Center.Insert(false);
        Track(Owner, Center);
        Center.Validate("Work Center Group Code", Owner);
        Center.Validate("Unit of Measure Code", Owner);
        Center.Validate("Shop Calendar Code", Owner);
        Center.Validate("Gen. Prod. Posting Group", Owner);
        Center.Validate(Capacity, 1);
        Center.Validate(Efficiency, 100);
        Center.Modify(true);
        Manufacturing.CalculateWorkCenterCalendar(Center, CalcDate('<-1Y>', WorkDate()), CalcDate('<1Y>', WorkDate()));
        Header."No." := Owner;
        Header.Type := Header.Type::Serial;
        Header.Insert(false);
        Track(Owner, Header);
        Manufacturing.CreateRoutingLine(Header, Line, '', '10', Line.Type::"Work Center", Owner);
        Track(Owner, Line);
        Line.Validate("Run Time", 60);
        Line.Modify(true);
        Header.Validate(Status, Header.Status::Certified);
        Header.Modify(true);
        Item.Validate("Routing No.", Owner);
        Item.Modify(true);
    end;

    /// <summary>Creates raw sales demand using only the item's owned posting setup, location and customer.</summary>
    procedure CreateDemand(Item: Record Item; var Sales: Record "Sales Header")
    var
        Customer: Record Customer;
        Line: Record "Sales Line";
        Owner: Code[10];
    begin
        Owner := CopyStr(Item."Gen. Prod. Posting Group", 1, 10);
        Customer."No." := Owner + 'CU';
        Customer.Name := Customer."No.";
        Customer.Insert(false);
        Track(Owner, Customer);
        Customer.Validate("Gen. Bus. Posting Group", Owner);
        Customer.Validate("VAT Bus. Posting Group", Owner);
        Customer.Validate("Customer Posting Group", Owner);
        Customer.Modify(true);
        Sales."Document Type" := Sales."Document Type"::Order;
        Sales."No." := Owner + 'SO';
        Sales.Insert(false);
        Track(Owner, Sales);
        Sales.Validate("Sell-to Customer No.", Customer."No.");
        Sales.Validate("Order Date", WorkDate());
        Sales.Validate("Posting Date", WorkDate());
        Sales.Validate("Shipment Date", CalcDate('<+1M>', WorkDate()));
        Sales.Modify(true);
        Line."Document Type" := Sales."Document Type";
        Line."Document No." := Sales."No.";
        Line."Line No." := 10000;
        Line.Insert(true);
        Track(Owner, Line);
        Line.Validate(Type, Line.Type::Item);
        Line.Validate("No.", Item."No.");
        Line.Validate("Location Code", Owner);
        Line.Validate(Quantity, 2);
        Line.Modify(true);
        Sales.Validate(Status, Sales.Status::Released);
        Sales.Modify(true);
    end;

    local procedure Track(Owner: Code[10]; Value: Variant)
    var
        Owned: Record "Mfg Planning Owned ori";
        Ref: RecordRef;
    begin
        Ref.GetTable(Value);
        Owned.Owner := Owner;
        Owned."Record ID" := Ref.RecordId();
        Owned.Insert();
    end;

    /// <summary>Deletes only exact tracked fixture records, clears owned calendar entries, and restores owned number-series changes.</summary>
    procedure Cleanup(ItemNo: Code[20])
    var
        Item: Record Item;
        Owned: Record "Mfg Planning Owned ori";
        Setup: Record "Manufacturing Setup";
        CalendarEntry: Record "Calendar Entry";
        Sales: Record "Sales Header";
        Ref: RecordRef;
        Owner: Code[10];
        OwnershipLbl: Label 'Only exact tracked raw fixture records may be removed.', Locked = true;
    begin
        if not Item.Get(ItemNo) then
            exit;
        Owner := CopyStr(Item."Gen. Prod. Posting Group", 1, 10);
        Owned.SetRange(Owner, Owner);
        if (Owner <> CopyStr(ItemNo, 1, 10)) or Owned.IsEmpty() then
            Error(OwnershipLbl);
        if Sales.Get(Sales."Document Type"::Order, Owner + 'SO') then begin
            Sales.Status := Sales.Status::Open;
            Sales.Modify(false);
            Sales.Delete(true);
        end;
        CalendarEntry.SetRange("No.", Owner);
        CalendarEntry.DeleteAll(false);
        Owned.SetRange(Owner, Owner);
        Owned.Ascending(false);
        if Owned.FindSet() then
            repeat
                if Owned."Restore Setup" then begin
                    if Setup.Get() then begin
                        if Setup."Planned Order Nos." = Owner then
                            Setup."Planned Order Nos." := Owned."Old Planned Nos.";
                        if Setup."Firm Planned Order Nos." = Owner then
                            Setup."Firm Planned Order Nos." := Owned."Old Firm Nos.";
                        if Setup."Released Order Nos." = Owner then
                            Setup."Released Order Nos." := Owned."Old Released Nos.";
                        Setup.Modify(true);
                    end;
                end else
                    if Ref.Get(Owned."Record ID") then
                        Ref.Delete(false);
            until Owned.Next() = 0;
        Owned.DeleteAll();
    end;
}
