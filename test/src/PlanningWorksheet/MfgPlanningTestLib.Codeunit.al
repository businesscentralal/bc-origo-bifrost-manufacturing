namespace Origo.Bifrost.Manufacturing.Test;

using Microsoft.Inventory.Item;
using Microsoft.Inventory.Requisition;
using Microsoft.Inventory.Tracking;
using Microsoft.Manufacturing.Document;
using Microsoft.Manufacturing.Planning;
using Microsoft.Sales.Document;
using Origo.Bifrost;
using System.TestLibraries.Utilities;

/// <summary>Builds isolated worksheets and calculates production suggestions from self-made sales demand.</summary>
codeunit 97686 "Mfg Planning Test Lib ori"
{
    var
        Data: Codeunit "Mfg Test Data ori";
        Raw: Codeunit "Mfg Planning RawData ori";
        Assert: Codeunit "Library Assert";

    /// <summary>Creates a uniquely named planning worksheet without using demonstration data.</summary>
    procedure CreateWorksheet(var Batch: Record "Requisition Wksh. Name")
    var
        WorksheetTemplate: Record "Req. Wksh. Template";
    begin
        WorksheetTemplate.Init();
        WorksheetTemplate.Name := CopyStr('X' + DelChr(Format(CreateGuid(), 0, 4), '=', '-'), 1, 10);
        WorksheetTemplate.Type := WorksheetTemplate.Type::Planning;
        WorksheetTemplate.Insert(true);
        Batch.Init();
        Batch."Worksheet Template Name" := WorksheetTemplate.Name;
        Batch.Name := 'CARRYOUT01';
        Batch.Insert(true);
    end;

    /// <summary>Calculates a native planning suggestion with routing and components from an owned sales order.</summary>
    procedure CalculateDemand(var Item: Record Item; var Sales: Record "Sales Header"; var Batch: Record "Requisition Wksh. Name"; var Line: Record "Requisition Line")
    var
        Calculate: Report "Calculate Plan - Plan. Wksh.";

    begin
        Raw.CreateItem(Item, true);
        Raw.CreateDemand(Item, Sales);
        CreateWorksheet(Batch);
        Item.SetRecFilter();
        Commit();
        Calculate.InitializeRequest(WorkDate(), CalcDate('<+2M>', WorkDate()), false, true, true, '', 0D, true);
        Calculate.SetTemplAndWorksheet(Batch."Worksheet Template Name", Batch.Name, true);
        Calculate.SetTableView(Item);
        Calculate.UseRequestPage(false);
        Calculate.RunModal();
        Line.SetRange("Worksheet Template Name", Batch."Worksheet Template Name");
        Line.SetRange("Journal Batch Name", Batch.Name);
        Line.SetRange("No.", Item."No.");
        Line.SetRange("Replenishment System", Line."Replenishment System"::"Prod. Order");
        Assert.IsTrue(Line.FindFirst(), 'Native calculation must produce the owned item suggestion.');
        Line.Validate("Accept Action Message", true);
        Line.Modify(true);
        Commit();
    end;

    /// <summary>Creates an accepted New suggestion for validation and rollback scenarios.</summary>
    procedure CreateLine(Batch: Record "Requisition Wksh. Name"; var Line: Record "Requisition Line"; Item: Record Item; LineNo: Integer)
    begin
        Line.Init();
        Line."Worksheet Template Name" := Batch."Worksheet Template Name";
        Line."Journal Batch Name" := Batch.Name;
        Line."Line No." := LineNo;
        Line.Insert(true);
        Line.Validate(Type, Line.Type::Item);
        Line.Validate("No.", Item."No.");
        Line.Validate("Replenishment System", Line."Replenishment System"::"Prod. Order");
        Line.Validate(Quantity, 2);
        Line."Action Message" := Line."Action Message"::New;
        Line."Accept Action Message" := true;
        Line."Starting Date" := CalcDate('<+10D>', WorkDate());
        Line."Ending Date" := CalcDate('<+12D>', WorkDate());
        Line."Due Date" := CalcDate('<+12D>', WorkDate());
        Line.Modify(true);
    end;

    /// <summary>References an existing production line with an explicit native action.</summary>
    procedure ReferenceOrder(var Line: Record "Requisition Line"; Order: Record "Production Order"; Action: Enum "Action Message Type")
    var
        OrderLine: Record "Prod. Order Line";
    begin
        OrderLine.SetRange(Status, Order.Status);
        OrderLine.SetRange("Prod. Order No.", Order."No.");
        OrderLine.FindFirst();
        Line."Action Message" := Action;
        Line."Ref. Order Type" := Line."Ref. Order Type"::"Prod. Order";
        Line."Ref. Order Status" := Order.Status;
        Line."Ref. Order No." := Order."No.";
        Line."Ref. Line No." := OrderLine."Line No.";
        Line.Modify(true);
    end;

    /// <summary>Creates an item from raw owned posting groups and units.</summary>
    procedure CreateItem(var Item: Record Item)
    begin
        Raw.CreateItem(Item, false);
    end;

    /// <summary>Creates and refreshes an owned manufactured order through the public dispatcher.</summary>
    procedure CreateRefreshedOrder(var Item: Record Item; var Order: Record "Production Order")
    var
        Schedule: Codeunit "Mfg Schedule Test Lib ori";
        Response: JsonObject;
        Text: Text;
    begin
        Raw.CreateItem(Item, true);
        Data.CreateOrder(Order, Item, Order.Status::"Firm Planned");
        Commit();
        Response := Data.Invoke("Message Type ori"::"Manufacturing.ProductionOrder.Refresh", Schedule.RefreshRequest(Order), 1033, false);
        Response.WriteTo(Text);
        Assert.AreEqual('Success', Data.TextValue(Response, 'status'), Text);
        Order.Get(Order.Status, Order."No.");
    end;

    /// <summary>Removes owned production orders and every exact raw fixture record.</summary>
    procedure CleanupItem(ItemNo: Code[20])
    var
        Item: Record Item;
        Owned: Record "Mfg Planning Owned ori";
        Schedule: Codeunit "Mfg Schedule Test Lib ori";
    begin
        Schedule.Cleanup(ItemNo);
        Raw.Cleanup(ItemNo);
        Assert.IsFalse(Item.Get(ItemNo), 'Owned parent item is removed.');
        Owned.SetRange(Owner, CopyStr(ItemNo, 1, 10));
        Assert.RecordIsEmpty(Owned);
        Commit();
    end;

    /// <summary>Builds a worksheet request, omitting confirmation when the count is negative.</summary>
    procedure Request(Batch: Record "Requisition Wksh. Name"; ExpectedCount: Integer): JsonObject
    var
        Result: JsonObject;
    begin
        Result.Add('worksheetTemplateName', Batch."Worksheet Template Name");
        Result.Add('journalBatchName', Batch.Name);
        if ExpectedCount >= 0 then
            Result.Add('expectedCount', ExpectedCount);
        exit(Result);
    end;

    /// <summary>Calls the public dispatcher in the requested language.</summary>
    procedure Invoke(Payload: JsonObject; LanguageId: Integer): JsonObject
    begin
        exit(Data.Invoke("Message Type ori"::"Manufacturing.PlanningWorksheet.CarryOut", Payload, LanguageId, false));
    end;

    /// <summary>Asserts the worksheet and business counts remain unchanged and the refusal is logged with a next step.</summary>
    procedure Refusal(Payload: JsonObject; Code: Text; LanguageId: Integer): JsonObject
    begin
        exit(Refusal(Payload, Code, LanguageId, false));
    end;

    /// <summary>Verifies a refusal with an explicit caller Omit Commit setting.</summary>
    procedure Refusal(Payload: JsonObject; Code: Text; LanguageId: Integer; OmitCommit: Boolean): JsonObject
    var
        Line: Record "Requisition Line";
        Order: Record "Production Order";
        OrderLine: Record "Prod. Order Line";
        Logger: Codeunit "Mfg Reopen Fixture ori";
        Response: JsonObject;
        MessageId: Guid;
        LineCount: Integer;
        OrderCount: Integer;
        OrderLineCount: Integer;
    begin
        LineCount := Line.Count();
        OrderCount := Order.Count();
        OrderLineCount := OrderLine.Count();
        Response := Data.Invoke("Message Type ori"::"Manufacturing.PlanningWorksheet.CarryOut", Payload, LanguageId, OmitCommit, MessageId);
        Data.AssertRefusal(Response, Code);
        Logger.AssertLoggedError(MessageId, Code);
        Assert.AreEqual(LineCount, Line.Count(), 'Refusal must preserve worksheet lines.');
        Assert.AreEqual(OrderCount, Order.Count(), 'Refusal must preserve production orders.');
        Assert.AreEqual(OrderLineCount, OrderLine.Count(), 'Refusal must preserve production lines.');
        exit(Response);
    end;

    /// <summary>Removes only the owned worksheet and its derived working records.</summary>
    procedure CleanupWorksheet(Batch: Record "Requisition Wksh. Name")
    var
        WorksheetTemplate: Record "Req. Wksh. Template";
        OwnedBatch: Record "Requisition Wksh. Name";
        Line: Record "Requisition Line";
    begin
        Line.SetRange("Worksheet Template Name", Batch."Worksheet Template Name");
        Line.SetRange("Journal Batch Name", Batch.Name);
        Line.DeleteAll(true);
        if OwnedBatch.Get(Batch."Worksheet Template Name", Batch.Name) then
            OwnedBatch.Delete(true);
        if WorksheetTemplate.Get(Batch."Worksheet Template Name") then
            WorksheetTemplate.Delete(true);
    end;
}
