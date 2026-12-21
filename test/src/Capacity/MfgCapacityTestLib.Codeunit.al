namespace Origo.Bifrost.Manufacturing.Test;

using Microsoft.Inventory.Ledger;
using Microsoft.Manufacturing.Capacity;
using Microsoft.Manufacturing.Document;
using Microsoft.Manufacturing.MachineCenter;
using Microsoft.Manufacturing.Routing;
using Microsoft.Manufacturing.Setup;
using Microsoft.Manufacturing.WorkCenter;
using Origo.Bifrost;
using System.TestLibraries.Utilities;

/// <summary>Builds owned raw-data centers and native scheduled production demand for issue 30.</summary>
codeunit 97659 "Mfg Capacity Test Lib ori"
{
    var
        BaseFixture: Codeunit "Mfg Reopen Fixture ori";
        Data: Codeunit "Mfg Test Data ori";
        Assert: Codeunit "Library Assert";

    /// <summary>Creates raw calendar, items, BOM, routing and released order, then schedules its routing natively.</summary>
    procedure Seed(Prefix: Code[10]; MachineRouting: Boolean)
    var
        Order: Record "Production Order";
        Line: Record "Prod. Order Line";
        Machine: Record "Machine Center";
        StopCode: Record Stop;
        Routing: Record "Routing Header";
        RoutingLine: Record "Routing Line";
        Need: Record "Prod. Order Capacity Need";
        ShopCalendar: Codeunit "Shop Calendar Management";
        Manufacturing: Codeunit "Library - Manufacturing";
    begin
        Cleanup(Prefix);
        BaseFixture.Seed(Prefix, Order);
        StopCode.Code := Prefix;
        StopCode.Insert();
        Machine."No." := Prefix + '-M';
        Machine.Validate("Work Center No.", Prefix);
        Machine."Gen. Prod. Posting Group" := Prefix;
        Machine.Capacity := 1;
        Machine.Efficiency := 100;
        Machine.Insert(true);
        ShopCalendar.CalculateSchedule("Capacity Type"::"Machine Center", Machine."No.", Prefix, WorkDate() - 30, WorkDate() + 30);
        if MachineRouting then begin
            Routing.Get(Prefix);
            Manufacturing.UpdateRoutingStatus(Routing, Routing.Status::New);
            RoutingLine.Get(Prefix, '', '10');
            RoutingLine.Validate(Type, RoutingLine.Type::"Machine Center");
            RoutingLine.Validate("No.", Machine."No.");
            RoutingLine.Modify(true);
            Manufacturing.UpdateRoutingStatus(Routing, Routing.Status::Certified);
        end;
        Order."Starting Date" := WorkDate();
        Order."Starting Time" := 080000T;
        Order."Ending Date" := WorkDate() + 1;
        Order."Ending Time" := 170000T;
        Order.Modify();
        Line.Get(Order.Status, Order."No.", 10000);
        Line."Starting Date" := Order."Starting Date";
        Line."Starting Time" := Order."Starting Time";
        Line."Ending Date" := Order."Ending Date";
        Line."Ending Time" := Order."Ending Time";
        Line.Modify();
        Manufacturing.RefreshProdOrder(Order, true, false, true, false, false);
        Need.SetRange(Status, Need.Status::Released);
        Need.SetRange("Prod. Order No.", Prefix);
        Assert.IsFalse(Need.IsEmpty(), 'Native refresh must generate capacity demand.');
        Commit();
    end;

    /// <summary>Removes only explicitly allowed fixture data, including machine calendars and scheduled demand.</summary>
    procedure Cleanup(Prefix: Code[10])
    var
        Need: Record "Prod. Order Capacity Need";
        Calendar: Record "Calendar Entry";
        Machine: Record "Machine Center";
        StopCode: Record Stop;
    begin
        if not (Prefix in ['X30CAPT', 'X30MCPW', 'X30MCPI']) then
            Error('Only owned issue 30 fixture prefixes can be cleaned.');
        Need.SetRange("Prod. Order No.", Prefix);
        Need.DeleteAll();
        Calendar.SetRange("Capacity Type", Calendar."Capacity Type"::"Machine Center");
        Calendar.SetRange("No.", Prefix + '-M');
        Calendar.DeleteAll();
        if Machine.Get(Prefix + '-M') then
            Machine.Delete(false);
        if StopCode.Get(Prefix) then
            StopCode.Delete();
        CleanupPostedCapacity(Prefix);
        BaseFixture.Cleanup(Prefix);
    end;

    /// <summary>Builds a complete daily load request for a fixture center.</summary>
    procedure Request(Prefix: Code[10]; Machine: Boolean) Result: JsonObject
    begin
        if Machine then begin
            Result.Add('type', 'machineCenter');
            Result.Add('no', Prefix + '-M');
        end else begin
            Result.Add('type', 'workCenter');
            Result.Add('no', Prefix);
        end;
        Result.Add('startingDate', Format(WorkDate(), 0, 9));
        Result.Add('endingDate', Format(WorkDate() + 1, 0, 9));
        Result.Add('periodType', 'day');
    end;

    /// <summary>Invokes the public dispatcher in a selected language.</summary>
    procedure Invoke(RequestJson: JsonObject; LanguageId: Integer) Response: JsonObject
    begin
        Response := Data.Invoke("Message Type ori"::"Manufacturing.CapacityLoad.Get", RequestJson, LanguageId, false);
    end;

    /// <summary>Checks response, next step, Foundation log and absence of business writes in both languages.</summary>
    procedure Refusal(RequestJson: JsonObject; ExpectedCode: Text)
    var
        Calendar: Record "Calendar Entry";
        Need: Record "Prod. Order Capacity Need";
        Entry: Record "Capacity Ledger Entry";
        Center: Record "Work Center";
        Machine: Record "Machine Center";
        Languages: List of [Integer];
        LanguageId: Integer;
        Counts: array[5] of Integer;
        MessageId: Guid;
        Response: JsonObject;
    begin
        Counts[1] := Calendar.Count();
        Counts[2] := Need.Count();
        Counts[3] := Entry.Count();
        Counts[4] := Center.Count();
        Counts[5] := Machine.Count();
        Languages.Add(1033);
        Languages.Add(1039);
        foreach LanguageId in Languages do begin
            Response := Data.Invoke("Message Type ori"::"Manufacturing.CapacityLoad.Get", RequestJson, LanguageId, false, MessageId);
            Data.AssertRefusal(Response, ExpectedCode);
            BaseFixture.AssertLoggedError(MessageId, ExpectedCode);
            Assert.AreEqual(Counts[1], Calendar.Count(), 'Calendar entries unchanged.');
            Assert.AreEqual(Counts[2], Need.Count(), 'Demand unchanged.');
            Assert.AreEqual(Counts[3], Entry.Count(), 'Ledger unchanged.');
            Assert.AreEqual(Counts[4], Center.Count(), 'Work centers unchanged.');
            Assert.AreEqual(Counts[5], Machine.Count(), 'Machine centers unchanged.');
        end;
    end;
    local procedure CleanupPostedCapacity(Prefix: Code[10])
    var
        Entry: Record "Capacity Ledger Entry";
        OtherEntry: Record "Capacity Ledger Entry";
        Register: Record "Item Register";
    begin
        Entry.SetRange("Work Center No.", Prefix);
        if Entry.FindFirst() then begin
            Register.SetFilter("From Capacity Entry No.", '>=%1', Entry."Entry No.");
            Entry.FindLast();
            Register.SetFilter("To Capacity Entry No.", '<=%1', Entry."Entry No.");
            if Register.FindSet() then
                repeat
                    OtherEntry.SetRange("Entry No.", Register."From Capacity Entry No.", Register."To Capacity Entry No.");
                    OtherEntry.SetFilter("Work Center No.", '<>%1', Prefix);
                    if OtherEntry.IsEmpty() and (Register."From Entry No." = 0) and (Register."To Entry No." = 0) then
                        Register.Delete();
                until Register.Next() = 0;
        end;
        Entry.SetRange("Order No.", '');
        Entry.DeleteAll();
    end;
}
