namespace Origo.Bifrost.Manufacturing.Test;

using Microsoft.Foundation.UOM;
using Microsoft.Inventory.Item;
using Microsoft.Inventory.Ledger;
using Microsoft.Inventory.Location;
using Microsoft.Inventory.Tracking;
using Microsoft.Manufacturing.Capacity;
using Microsoft.Manufacturing.Document;
using Microsoft.Manufacturing.WorkCenter;

/// <summary>
/// Issue 27: production orders built from raw records, no CRONUS data. A and B are released, have routing and are short of the
/// same component item. C is released and has neither routing nor a remaining component. D is released and its component
/// is in stock. M exists as Firm Planned and as Finished.
/// </summary>
codeunit 97603 "Mfg Print Fixture ori"
{
    /// <summary>Creates the items, the work center and the orders of one prefix.</summary>
    procedure Seed(Prefix: Code[10])
    var
        UnitOfMeasure: Record "Unit of Measure";
        CapacityUnit: Record "Capacity Unit of Measure";
        Location: Record Location;
        WorkCenter: Record "Work Center";
        Status: Enum "Production Order Status";
    begin
        AssertPrefix(Prefix);
        UnitOfMeasure.Code := Prefix;
        UnitOfMeasure.Description := Prefix;
        UnitOfMeasure.Insert(false);
        CapacityUnit.Code := Prefix;
        CapacityUnit.Type := CapacityUnit.Type::Minutes;
        CapacityUnit.Insert(false);
        Location.Code := Prefix;
        Location.Name := Prefix;
        Location.Insert(false);
        WorkCenter."No." := Prefix;
        WorkCenter.Name := Prefix;
        WorkCenter."Unit of Measure Code" := Prefix;
        WorkCenter.Insert(false);
        CreateItem(Prefix, 'P');
        CreateItem(Prefix, 'SHORT');
        CreateItem(Prefix, 'STOCK');
        AddStock(Prefix, ItemNo(Prefix, 'STOCK'), 100);
        CreateOrder(Prefix, 'A', Status::Released, 'SHORT', 5, true);
        CreateOrder(Prefix, 'B', Status::Released, 'SHORT', 7, true);
        CreateOrder(Prefix, 'C', Status::Released, 'SHORT', 0, false);
        CreateOrder(Prefix, 'D', Status::Released, 'STOCK', 5, true);
        CreateOrder(Prefix, 'M', Status::"Firm Planned", 'SHORT', 5, true);
        CreateOrder(Prefix, 'M', Status::Finished, 'SHORT', 5, true);
    end;

    /// <summary>Removes everything Seed created for the prefix.</summary>
    procedure Cleanup(Prefix: Code[10])
    var
        UnitOfMeasure: Record "Unit of Measure";
        CapacityUnit: Record "Capacity Unit of Measure";
        Location: Record Location;
        WorkCenter: Record "Work Center";
        Item: Record Item;
        ItemUnitOfMeasure: Record "Item Unit of Measure";
        ItemLedgerEntry: Record "Item Ledger Entry";
        ReservationEntry: Record "Reservation Entry";
        ProductionOrder: Record "Production Order";
        ProdOrderLine: Record "Prod. Order Line";
        ProdOrderComponent: Record "Prod. Order Component";
        ProdOrderRoutingLine: Record "Prod. Order Routing Line";
        OwnRecords: Text;
    begin
        AssertPrefix(Prefix);
        OwnRecords := Prefix + '-*';
        ReservationEntry.SetFilter("Source ID", OwnRecords);
        ReservationEntry.DeleteAll(false);
        ProdOrderRoutingLine.SetFilter("Prod. Order No.", OwnRecords);
        ProdOrderRoutingLine.DeleteAll(false);
        ProdOrderComponent.SetFilter("Prod. Order No.", OwnRecords);
        ProdOrderComponent.DeleteAll(false);
        ProdOrderLine.SetFilter("Prod. Order No.", OwnRecords);
        ProdOrderLine.DeleteAll(false);
        ProductionOrder.SetFilter("No.", OwnRecords);
        ProductionOrder.DeleteAll(false);
        ItemLedgerEntry.SetFilter("Item No.", OwnRecords);
        ItemLedgerEntry.DeleteAll(false);
        ItemUnitOfMeasure.SetFilter("Item No.", OwnRecords);
        ItemUnitOfMeasure.DeleteAll(false);
        Item.SetFilter("No.", OwnRecords);
        Item.DeleteAll(false);
        if WorkCenter.Get(Prefix) then
            WorkCenter.Delete(false);
        if Location.Get(Prefix) then
            Location.Delete(false);
        if CapacityUnit.Get(Prefix) then
            CapacityUnit.Delete(false);
        if UnitOfMeasure.Get(Prefix) then
            UnitOfMeasure.Delete(false);
    end;

    /// <summary>Returns the number of a fixture order.</summary>
    procedure OrderNo(Prefix: Code[10]; Name: Text): Code[20]
    begin
        exit(CopyStr(Prefix + '-' + Name, 1, 20));
    end;

    /// <summary>Returns the number of a fixture item.</summary>
    procedure ItemNo(Prefix: Code[10]; Name: Text): Code[20]
    begin
        exit(CopyStr(Prefix + '-' + Name, 1, 20));
    end;

    /// <summary>Reserves the whole component of an order from the output of the same order, as the material requisition skips it.</summary>
    procedure ReserveFromSameOrder(Prefix: Code[10]; Name: Text)
    var
        ProdOrderComponent: Record "Prod. Order Component";
        ReservationEntry: Record "Reservation Entry";
        EntryNo: Integer;
    begin
        ProdOrderComponent.Get("Production Order Status"::Released, OrderNo(Prefix, Name), 10000, 10000);
        if ReservationEntry.FindFirst() then
            EntryNo := ReservationEntry."Entry No.";
        if EntryNo > 0 then
            EntryNo := 0;
        EntryNo -= 1;
        ReservationEntry.Init();
        ReservationEntry."Entry No." := EntryNo;
        ReservationEntry.Positive := false;
        ReservationEntry."Source Type" := Database::"Prod. Order Component";
        ReservationEntry."Source Subtype" := ProdOrderComponent.Status.AsInteger();
        ReservationEntry."Source ID" := ProdOrderComponent."Prod. Order No.";
        ReservationEntry."Source Prod. Order Line" := ProdOrderComponent."Prod. Order Line No.";
        ReservationEntry."Source Ref. No." := ProdOrderComponent."Line No.";
        ReservationEntry."Item No." := ProdOrderComponent."Item No.";
        ReservationEntry."Quantity (Base)" := -ProdOrderComponent."Remaining Qty. (Base)";
        ReservationEntry.Insert(false);
        ReservationEntry.Positive := true;
        ReservationEntry."Source Type" := Database::"Prod. Order Line";
        ReservationEntry."Source Ref. No." := 0;
        ReservationEntry."Quantity (Base)" := ProdOrderComponent."Remaining Qty. (Base)";
        ReservationEntry.Insert(false);
    end;

    local procedure AssertPrefix(Prefix: Code[10])
    begin
        if (StrLen(Prefix) < 6) or (CopyStr(Prefix, 1, 3) <> 'X27') then
            Error('Only issue 27 fixture prefixes are allowed.');
    end;

    local procedure CreateItem(Prefix: Code[10]; Name: Text)
    var
        Item: Record Item;
        ItemUnitOfMeasure: Record "Item Unit of Measure";
    begin
        Item."No." := ItemNo(Prefix, Name);
        Item.Description := Item."No.";
        Item."Base Unit of Measure" := Prefix;
        Item.Insert(false);
        ItemUnitOfMeasure."Item No." := Item."No.";
        ItemUnitOfMeasure.Code := Prefix;
        ItemUnitOfMeasure."Qty. per Unit of Measure" := 1;
        ItemUnitOfMeasure.Insert(false);
    end;

    /// <summary>A negative entry number cannot meet a number Business Central gives out.</summary>
    local procedure AddStock(Prefix: Code[10]; StockItemNo: Code[20]; Quantity: Decimal)
    var
        ItemLedgerEntry: Record "Item Ledger Entry";
        EntryNo: Integer;
    begin
        if ItemLedgerEntry.FindFirst() then
            EntryNo := ItemLedgerEntry."Entry No.";
        if EntryNo > 0 then
            EntryNo := 0;
        ItemLedgerEntry.Init();
        ItemLedgerEntry."Entry No." := EntryNo - 1;
        ItemLedgerEntry."Item No." := StockItemNo;
        ItemLedgerEntry."Location Code" := Prefix;
        ItemLedgerEntry."Posting Date" := WorkDate();
        ItemLedgerEntry.Quantity := Quantity;
        ItemLedgerEntry."Remaining Quantity" := Quantity;
        ItemLedgerEntry.Open := true;
        ItemLedgerEntry.Positive := true;
        ItemLedgerEntry.Insert(false);
    end;

    local procedure CreateOrder(Prefix: Code[10]; Name: Text; Status: Enum "Production Order Status"; ComponentName: Text; RemainingQuantity: Decimal; WithRouting: Boolean)
    var
        ProductionOrder: Record "Production Order";
        ProdOrderLine: Record "Prod. Order Line";
        ProdOrderComponent: Record "Prod. Order Component";
        ProdOrderRoutingLine: Record "Prod. Order Routing Line";
    begin
        ProductionOrder.Status := Status;
        ProductionOrder."No." := OrderNo(Prefix, Name);
        ProductionOrder.Description := ProductionOrder."No.";
        ProductionOrder."Source Type" := ProductionOrder."Source Type"::Item;
        ProductionOrder."Source No." := ItemNo(Prefix, 'P');
        ProductionOrder.Quantity := 1;
        ProductionOrder."Location Code" := Prefix;
        ProductionOrder."Due Date" := WorkDate() + 1;
        ProductionOrder.Insert(false);

        ProdOrderLine.Status := Status;
        ProdOrderLine."Prod. Order No." := ProductionOrder."No.";
        ProdOrderLine."Line No." := 10000;
        ProdOrderLine."Item No." := ItemNo(Prefix, 'P');
        ProdOrderLine."Location Code" := Prefix;
        ProdOrderLine.Quantity := 1;
        ProdOrderLine."Remaining Quantity" := 1;
        ProdOrderLine."Remaining Qty. (Base)" := 1;
        ProdOrderLine."Unit of Measure Code" := Prefix;
        ProdOrderLine."Due Date" := ProductionOrder."Due Date";
        ProdOrderLine.Insert(false);

        ProdOrderComponent.Status := Status;
        ProdOrderComponent."Prod. Order No." := ProductionOrder."No.";
        ProdOrderComponent."Prod. Order Line No." := 10000;
        ProdOrderComponent."Line No." := 10000;
        ProdOrderComponent."Item No." := ItemNo(Prefix, ComponentName);
        ProdOrderComponent.Description := ProdOrderComponent."Item No.";
        ProdOrderComponent."Location Code" := Prefix;
        ProdOrderComponent."Unit of Measure Code" := Prefix;
        ProdOrderComponent."Quantity per" := 5;
        ProdOrderComponent."Expected Quantity" := 5;
        ProdOrderComponent."Remaining Quantity" := RemainingQuantity;
        ProdOrderComponent."Remaining Qty. (Base)" := RemainingQuantity;
        ProdOrderComponent."Due Date" := ProductionOrder."Due Date";
        ProdOrderComponent.Insert(false);

        if not WithRouting then
            exit;
        ProdOrderRoutingLine.Status := Status;
        ProdOrderRoutingLine."Prod. Order No." := ProductionOrder."No.";
        ProdOrderRoutingLine."Routing Reference No." := 10000;
        ProdOrderRoutingLine."Routing No." := Prefix;
        ProdOrderRoutingLine."Operation No." := '10';
        ProdOrderRoutingLine.Type := ProdOrderRoutingLine.Type::"Work Center";
        ProdOrderRoutingLine."No." := Prefix;
        ProdOrderRoutingLine."Work Center No." := Prefix;
        ProdOrderRoutingLine.Description := Prefix;
        ProdOrderRoutingLine."Starting Date" := WorkDate();
        ProdOrderRoutingLine."Ending Date" := WorkDate() + 1;
        ProdOrderRoutingLine."Expected Capacity Need" := 3600000;
        ProdOrderRoutingLine.Insert(false);
    end;
}
