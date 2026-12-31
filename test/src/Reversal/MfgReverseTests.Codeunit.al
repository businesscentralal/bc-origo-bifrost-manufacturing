namespace Origo.Bifrost.Manufacturing.Test;

using Microsoft.Inventory.Ledger;
using Microsoft.Manufacturing.Capacity;
using Microsoft.Manufacturing.Document;
using Microsoft.Manufacturing.WorkCenter;
using Origo.Bifrost;
using System.TestLibraries.Utilities;

/// <summary>Issue 25 acceptance through the public dispatcher with raw owned data and logged refusals.</summary>
codeunit 97653 "Mfg Reverse Tests ori"
{
    Subtype = Test;
    TestPermissions = Disabled;

    var
        Lib: Codeunit "Mfg Reverse Test Lib ori";
        Data: Codeunit "Mfg Test Data ori";
        Fixture: Codeunit "Mfg Reopen Fixture ori";
        Assert: Codeunit "Library Assert";

    [Test]
    [HandlerFunctions('ConfirmNative,MessageNative')]
    procedure AC01_OutputTenAndLastCapacity_1033()
    begin
        OutputLifecycle(1033);
    end;

    [Test]
    [HandlerFunctions('ConfirmNative,MessageNative')]
    procedure AC01_OutputTenAndLastCapacity_1039()
    begin
        OutputLifecycle(1039);
    end;

    local procedure OutputLifecycle(LanguageId: Integer)
    var
        Order: Record "Production Order";
        Line: Record "Prod. Order Line";
        Entry: Record "Item Ledger Entry";
        Capacity: Record "Capacity Ledger Entry";
        Response: JsonObject;
        Token: JsonToken;
        Detail: JsonToken;
        Request: JsonObject;
        OriginalNo: Integer;
        OriginalQuantity: Decimal;
        OriginalDate: Date;
        OriginalDimensions: Integer;
        OriginalCapacityNo: Integer;
        Raw: Text;
    begin
        Lib.Seed('X25REV', false, Order);
        Lib.PostOrder(Order);
        OriginalNo := Lib.Original(Order, Entry."Entry Type"::Output);
        Entry.Get(OriginalNo);
        OriginalQuantity := Entry.Quantity;
        OriginalDate := Entry."Posting Date";
        OriginalDimensions := Entry."Dimension Set ID";
        Assert.AreEqual(10, OriginalQuantity, 'Fixture posted output ten.');
        OriginalCapacityNo := LastCapacityNo(Order);
        Request := Lib.Request(Order, OriginalNo);
        Response := Data.Invoke("Message Type ori"::"Manufacturing.Output.Reverse", Request, LanguageId, false);
        Response.WriteTo(Raw);
        Assert.AreEqual('Success', Data.TextValue(Response, 'status'), Raw);
        Response.Get('reversed', Token);
        Token.AsArray().Get(0, Detail);
        Entry.Get(Data.NumberValue(Detail.AsObject(), 'newEntryNo'));
        Assert.AreEqual(-10, Entry.Quantity, 'Correcting output is minus ten.');
        Assert.AreEqual(OriginalDate, Entry."Posting Date", 'Original posting date preserved.');
        Assert.AreEqual(OriginalDimensions, Entry."Dimension Set ID", 'Original dimensions preserved.');
        Entry.Get(OriginalNo);
        Assert.AreEqual(OriginalQuantity, Entry.Quantity, 'Original posted quantity unchanged.');
        Line.Get(Order.Status, Order."No.", 10000);
        Assert.AreEqual(10, Line."Remaining Quantity", 'All output is again outstanding.');
        Capacity.SetRange("Order No.", Order."No.");
        Capacity.SetRange(Reversed, true);
        Assert.AreEqual(2, Capacity.Count(), 'Original and correcting last-operation capacity are linked as reversed.');
        AssertLinkedPair(Response, Order, OriginalCapacityNo);
        Refusal("Message Type ori"::"Manufacturing.Output.Reverse", Request, 'PreconditionFailed', LanguageId);
        Lib.Cleanup('X25REV');
        Commit();
    end;

    [Test]
    [HandlerFunctions('ConfirmNative,MessageNative')]
    procedure Issue89_StaleItemRegisterLeavesCapacityUnlinked_1033()
    begin
        StaleRegisterLifecycle(1033);
    end;

    [Test]
    [HandlerFunctions('ConfirmNative,MessageNative')]
    procedure Issue89_StaleItemRegisterLeavesCapacityUnlinked_1039()
    begin
        StaleRegisterLifecycle(1039);
    end;

    local procedure StaleRegisterLifecycle(LanguageId: Integer)
    var
        Order: Record "Production Order";
        Capacity: Record "Capacity Ledger Entry";
        Register: Record "Item Register";
        Response: JsonObject;
        Row: JsonObject;
        OriginalNo: Integer;
        OriginalCapacityNo: Integer;
        Raw: Text;
    begin
        Lib.Seed('X25REV', false, Order);
        Lib.PostOrder(Order);
        OriginalNo := Lib.Original(Order, "Item Ledger Entry Type"::Output);
        OriginalCapacityNo := LastCapacityNo(Order);
        // A register left over deleted entries: it covers the reused entry number, holds no capacity and sorts first.
        Register."No." := -1;
        Register."From Entry No." := OriginalNo;
        Register."To Entry No." := OriginalNo;
        Register.Insert();
        Response := Data.Invoke("Message Type ori"::"Manufacturing.Output.Reverse", Lib.Request(Order, OriginalNo), LanguageId, false);
        Response.WriteTo(Raw);
        Assert.AreEqual('Success', Data.TextValue(Response, 'status'), Raw);
        Row := CapacityRow(Response);
        Assert.AreEqual(0, Data.NumberValue(Row, 'originalEntryNo'), 'Business Central could not identify the original capacity entry.');
        Capacity.Get(Data.NumberValue(Row, 'newEntryNo'));
        Assert.IsFalse(Capacity.Reversed, 'Correcting capacity is not marked Reversed.');
        Assert.AreEqual(0, Capacity."Reversed Entry No.", 'The app writes no link itself.');
        Capacity.Get(OriginalCapacityNo);
        Assert.IsFalse(Capacity.Reversed, 'Original capacity is not marked Reversed.');
        Register.Delete();
        Lib.Cleanup('X25REV');
        Commit();
    end;

    local procedure LastCapacityNo(Order: Record "Production Order"): Integer
    var
        Capacity: Record "Capacity Ledger Entry";
    begin
        Capacity.SetRange("Order No.", Order."No.");
        Capacity.FindLast();
        exit(Capacity."Entry No.");
    end;

    local procedure CapacityRow(Response: JsonObject): JsonObject
    var
        Token: JsonToken;
        Row: JsonToken;
    begin
        Response.Get('capacityEntriesReversed', Token);
        Assert.AreEqual(1, Token.AsArray().Count(), 'One last-operation capacity correction.');
        Token.AsArray().Get(0, Row);
        exit(Row.AsObject());
    end;

    local procedure AssertLinkedPair(Response: JsonObject; Order: Record "Production Order"; OriginalCapacityNo: Integer)
    var
        Capacity: Record "Capacity Ledger Entry";
        Row: JsonObject;
        NewNo: Integer;
    begin
        Row := CapacityRow(Response);
        NewNo := Data.NumberValue(Row, 'newEntryNo');
        Assert.AreEqual(OriginalCapacityNo, Data.NumberValue(Row, 'originalEntryNo'), 'The answer names the original capacity entry.');
        Assert.AreEqual(LastCapacityNo(Order), NewNo, 'The answer names the correcting capacity entry.');
        Assert.AreEqual('10', Data.TextValue(Row, 'operationNo'), 'Last operation.');
        Capacity.Get(NewNo);
        Assert.AreEqual(OriginalCapacityNo, Capacity."Reversed Entry No.", 'The correction points to the original.');
        Capacity.Get(OriginalCapacityNo);
        Assert.AreEqual(NewNo, Capacity."Reversed by Entry No.", 'The original points to the correction.');
    end;

    [Test]
    [HandlerFunctions('ConfirmNative,MessageNative')]
    procedure AC02_ConsumptionReturnsToSameLot()
    var
        Order: Record "Production Order";
        Entry: Record "Item Ledger Entry";
        Request: JsonObject;
        Response: JsonObject;
        Token: JsonToken;
        Detail: JsonToken;
        OriginalNo: Integer;
        Raw: Text;
    begin
        Lib.Seed('X25REV', true, Order);
        OriginalNo := Lib.Original(Order, Entry."Entry Type"::Consumption);
        Request := Lib.Request(Order, OriginalNo);
        Response := Data.Invoke("Message Type ori"::"Manufacturing.Consumption.Reverse", Request, 1039, false);
        Response.WriteTo(Raw);
        Assert.AreEqual('Success', Data.TextValue(Response, 'status'), Raw);
        Response.Get('reversed', Token);
        Token.AsArray().Get(0, Detail);
        Entry.Get(Data.NumberValue(Detail.AsObject(), 'newEntryNo'));
        Assert.AreEqual(50, Entry.Quantity, 'Consumed fifty returned.');
        Assert.AreEqual('X25REV-LOT', Entry."Lot No.", 'Returns to original lot.');
        Entry.Get(OriginalNo);
        Assert.AreEqual(-50, Entry.Quantity, 'Original consumption remains.');
        Refusal("Message Type ori"::"Manufacturing.Consumption.Reverse", Request, 'PreconditionFailed', 1039);
        Lib.Cleanup('X25REV');
        Commit();
    end;

    [Test]
    procedure Issue83_EmptyRequestsUseEntryTerminology()
    var
        Request: JsonObject;
        Types: List of [Enum "Message Type ori"];
        Type: Enum "Message Type ori";
    begin
        // Issue #83 AC3: public refusals need no posted fixture and preserve all posting counts.
        Types.Add("Message Type ori"::"Manufacturing.Output.Reverse");
        Types.Add("Message Type ori"::"Manufacturing.Consumption.Reverse");
        foreach Type in Types do begin
            Refusal(Type, Request, 'MissingParameter', 1033);
            Refusal(Type, Request, 'MissingParameter', 1039);
        end;
    end;

    [Test]
    procedure AC03_ConfirmationRequiredAndMismatch()
    var
        Order: Record "Production Order";
        Entry: Record "Item Ledger Entry";
        Request: JsonObject;
    begin
        Lib.Seed('X25REV', false, Order);
        Lib.PostOrder(Order);
        Request := Lib.Request(Order, Lib.Original(Order, Entry."Entry Type"::Output));
        Request.Remove('expectedCount');
        Refusal("Message Type ori"::"Manufacturing.Output.Reverse", Request, 'ConfirmationRequired', 1033);
        Request.Add('expectedCount', 2);
        Refusal("Message Type ori"::"Manufacturing.Output.Reverse", Request, 'ConfirmationMismatch', 1039);
        Lib.Cleanup('X25REV');
        Commit();
    end;

    [Test]
    procedure Issue83_FeatureConfirmationTerminology()
    var
        Order: Record "Production Order";
        Types: List of [Enum "Message Type ori"];
        Type: Enum "Message Type ori";
        Languages: List of [Integer];
        LanguageId: Integer;
        Request: JsonObject;
        Response: JsonObject;
        EntryType: Enum "Item Ledger Entry Type";
        Expected: Text;
    begin
        // Issue #83 AC1: the feature still requires confirmation when the optional Foundation preview is off.
        Lib.Seed('X25REV', false, Order);
        Lib.PostOrder(Order);
        Types.Add("Message Type ori"::"Manufacturing.Output.Reverse");
        Types.Add("Message Type ori"::"Manufacturing.Consumption.Reverse");
        Languages.Add(1033);
        Languages.Add(1039);
        foreach Type in Types do begin
            if Type = "Message Type ori"::"Manufacturing.Output.Reverse" then
                EntryType := EntryType::Output
            else
                EntryType := EntryType::Consumption;
            foreach LanguageId in Languages do begin
                Request := Lib.Request(Order, Lib.Original(Order, EntryType));
                Request.Remove('expectedCount');
                Response := FeatureConfirmationRefusal(Type, Request, 'ConfirmationRequired', LanguageId);
                if LanguageId = 1039 then
                    Expected := 'Staðfestu fjölda valinna vöru- eða afkastafærslna með expectedCount.'
                else
                    Expected := 'Confirm the number of selected ledger entries with expectedCount.';
                Assert.AreEqual(Expected, Data.TextValue(Response, 'error'), 'Feature confirmation retains its exact requested-language wording.');
            end;
        end;
        Lib.Cleanup('X25REV');
        Commit();
    end;

    local procedure FeatureConfirmationRefusal(Type: Enum "Message Type ori"; Request: JsonObject; Code: Text; LanguageId: Integer): JsonObject
    var
        StatusLib: Codeunit "Mfg Status Test Lib ori";
        Setup: RecordRef;
        ConfirmField: FieldRef;
        Response: JsonObject;
        MessageId: Guid;
        OriginalConfirm: Boolean;
        CountsBefore: Text;
    begin
        Setup.Open(Database::"Setup ori");
        Setup.FindFirst();
        ConfirmField := Setup.Field(36);
        OriginalConfirm := ConfirmField.Value();
        Setup.Close();
        CountsBefore := Lib.Snapshot();
        StatusLib.SetConfirmRequired(false);
        Commit();
        Response := Data.Invoke(Type, Request, LanguageId, false, MessageId);
        StatusLib.SetConfirmRequired(OriginalConfirm);
        Commit();
        Data.AssertRefusal(Response, Code);
        Fixture.AssertLoggedError(MessageId, Code);
        Assert.AreEqual(CountsBefore, Lib.Snapshot(), 'Mandatory feature confirmation changes no posting or production rows.');
        exit(Response);
    end;

    [Test]
    procedure C1_InputRefusalsAndConflictingIdentifiers()
    var
        Order: Record "Production Order";
        Other: Record "Production Order";
        Entry: Record "Item Ledger Entry";
        Request: JsonObject;
        Entries: JsonArray;
    begin
        Lib.Seed('X25REV', false, Order);
        Lib.PostOrder(Order);
        Refusal("Message Type ori"::"Manufacturing.Output.Reverse", Request, 'MissingParameter', 1033);
        Request := Lib.Request(Order, Lib.Original(Order, Entry."Entry Type"::Output));
        Request.Add('unexpected', true);
        Refusal("Message Type ori"::"Manufacturing.Output.Reverse", Request, 'UnknownParameter', 1039);
        Request.Remove('unexpected');
        Request.Replace('prodOrderNo', true);
        Refusal("Message Type ori"::"Manufacturing.Output.Reverse", Request, 'InvalidParameterFormat', 1039);
        Request.Replace('prodOrderNo', Order."No.");
        Request.Replace('itemLedgerEntryNos', 'bad');
        Refusal("Message Type ori"::"Manufacturing.Output.Reverse", Request, 'InvalidParameterFormat', 1033);
        Clear(Entries);
        Entries.Add(2147483647);
        Request.Replace('itemLedgerEntryNos', Entries);
        Refusal("Message Type ori"::"Manufacturing.Output.Reverse", Request, 'RecordNotFound', 1039);
        Request := Lib.Request(Order, Lib.Original(Order, Entry."Entry Type"::Consumption));
        Refusal("Message Type ori"::"Manufacturing.Output.Reverse", Request, 'InvalidParameterFormat', 1033);
        Lib.Seed('X25OTHER', false, Other);
        Request := Lib.Request(Order, Lib.Original(Order, Entry."Entry Type"::Output));
        Request.Add('systemId', Format(Other.SystemId, 0, 4));
        Refusal("Message Type ori"::"Manufacturing.Output.Reverse", Request, 'ConflictingIdentifiers', 1039);
        Request.Remove('systemId');
        Request.Replace('prodOrderNo', Other."No.");
        Refusal("Message Type ori"::"Manufacturing.Output.Reverse", Request, 'InvalidParameterFormat', 1033);
        Lib.Cleanup('X25OTHER');
        Lib.Cleanup('X25REV');
        Commit();
    end;

    [Test]
    [HandlerFunctions('ConfirmNative')]
    procedure AC04_LastCapacityAndSubcontractingRefused()
    var
        Order: Record "Production Order";
        Capacity: Record "Capacity Ledger Entry";
        Center: Record "Work Center";
        Request: JsonObject;
        Entries: JsonArray;
    begin
        Lib.Seed('X25REV', false, Order);
        Lib.PostOrder(Order);
        Capacity.SetRange("Order No.", Order."No.");
        Capacity.FindFirst();
        Request.Add('prodOrderNo', Order."No.");
        Entries.Add(Capacity."Entry No.");
        Request.Add('capacityLedgerEntryNos', Entries);
        Request.Add('expectedCount', 1);
        Refusal("Message Type ori"::"Manufacturing.Output.Reverse", Request, 'PreconditionFailed', 1033);
        Center.Get('X25REV');
        Center."Subcontractor No." := 'X25-UNUSED';
        Center.Modify();
        Commit();
        Request := Lib.Request(Order, Lib.Original(Order, "Item Ledger Entry Type"::Output));
        Refusal("Message Type ori"::"Manufacturing.Output.Reverse", Request, 'PreconditionFailed', 1039);
        Lib.Cleanup('X25REV');
        Commit();
    end;

    [Test]
    procedure AC04_FinishedOrderAndDuplicateRefused()
    var
        Order: Record "Production Order";
        Request: JsonObject;
        Entries: JsonArray;
        Number: Integer;
    begin
        Lib.Seed('X25REV', false, Order);
        Lib.PostOrder(Order);
        Number := Lib.Original(Order, "Item Ledger Entry Type"::Output);
        Request := Lib.Request(Order, Number);
        Entries.Add(Number);
        Entries.Add(Number);
        Request.Replace('itemLedgerEntryNos', Entries);
        Refusal("Message Type ori"::"Manufacturing.Output.Reverse", Request, 'InvalidParameterFormat', 1033);
        Fixture.FinishAndAdjust(Order);
        Commit();
        Request := Lib.Request(Order, Number);
        Refusal("Message Type ori"::"Manufacturing.Output.Reverse", Request, 'PreconditionFailed', 1039);
        Request := Lib.Request(Order, Lib.Original(Order, "Item Ledger Entry Type"::Consumption));
        Refusal("Message Type ori"::"Manufacturing.Consumption.Reverse", Request, 'PreconditionFailed', 1033);
        Lib.Cleanup('X25REV');
        Commit();
    end;

    [Test]
    [HandlerFunctions('ConfirmNative')]
    procedure C1_BatchRollsBackAfterNativePostedEntry()
    var
        Order: Record "Production Order";
        Capacity: Record "Capacity Ledger Entry";
        Entry: Record "Item Ledger Entry";
        Fault: Codeunit "Mfg Reverse Fault ori";
        StatusLib: Codeunit "Mfg Status Test Lib ori";
        Request: JsonObject;
        Response: JsonObject;
    begin
        Lib.Seed('X25REV', false, Order);
        Lib.PostOrder(Order);
        Capacity.SetRange("Order No.", Order."No.");
        Capacity.FindFirst();
        Request := Lib.Request(Order, Lib.Original(Order, Entry."Entry Type"::Output));
        BindSubscription(Fault);
        Response := Refusal("Message Type ori"::"Manufacturing.Output.Reverse", Request, 'PreconditionFailed', 1033);
        UnbindSubscription(Fault);
        Assert.IsTrue(StatusLib.ResponseContains(Response, 'Injected reversal rollback probe'), 'Failure occurred after native correction posting.');
        Entry.Get(Lib.Original(Order, Entry."Entry Type"::Output));
        Assert.AreEqual(10, Entry."Remaining Quantity", 'Native correcting output rolled back.');
        Capacity.Get(Capacity."Entry No.");
        Assert.IsFalse(Capacity.Reversed, 'Native capacity reversal rolled back.');
        Lib.Cleanup('X25REV');
        Commit();
    end;

    [Test]
    [HandlerFunctions('ConfirmNative,MessageNative')]
    procedure AC01_IntermediateCapacityOnly()
    var
        Order: Record "Production Order";
        Capacity: Record "Capacity Ledger Entry";
        Entry: Record "Item Ledger Entry";
        Request: JsonObject;
        Entries: JsonArray;
        Response: JsonObject;
        Raw: Text;
    begin
        Lib.Seed('X25REV', false, Order);
        Lib.AddOperation(Order);
        Lib.PostOrder(Order, 3);
        Capacity.SetRange("Order No.", Order."No.");
        Capacity.SetRange("Operation No.", '10');
        Capacity.FindFirst();
        Request.Add('prodOrderNo', Order."No.");
        Entries.Add(Capacity."Entry No.");
        Request.Add('capacityLedgerEntryNos', Entries);
        Request.Add('expectedCount', 1);
        Response := Data.Invoke("Message Type ori"::"Manufacturing.Output.Reverse", Request, 1033, false);
        Response.WriteTo(Raw);
        Assert.AreEqual('Success', Data.TextValue(Response, 'status'), Raw);
        Entry.Get(Lib.Original(Order, Entry."Entry Type"::Output));
        Assert.AreEqual(10, Entry.Quantity, 'Intermediate reversal leaves output quantity.');
        Capacity.Get(Capacity."Entry No.");
        Assert.IsTrue(Capacity.Reversed, 'Intermediate operation reversed.');
        Lib.Cleanup('X25REV');
        Commit();
    end;

    [Test]
    [HandlerFunctions('ConfirmNative,MessageNative')]
    procedure Issue107_LastOperationRunTimeOnly_1033()
    begin
        LastOperationTimeOnly('runTime', 1033);
    end;

    [Test]
    [HandlerFunctions('ConfirmNative,MessageNative')]
    procedure Issue107_LastOperationRunTimeOnly_1039()
    begin
        LastOperationTimeOnly('runTime', 1039);
    end;

    [Test]
    [HandlerFunctions('ConfirmNative,MessageNative')]
    procedure Issue107_LastOperationSetupTimeOnly_1033()
    begin
        LastOperationTimeOnly('setupTime', 1033);
    end;

    [Test]
    [HandlerFunctions('ConfirmNative,MessageNative')]
    procedure Issue107_LastOperationSetupTimeOnly_1039()
    begin
        LastOperationTimeOnly('setupTime', 1039);
    end;

    local procedure LastOperationTimeOnly(TimeField: Text; LanguageId: Integer)
    var
        Order: Record "Production Order";
        Line: Record "Prod. Order Line";
        Original: Record "Capacity Ledger Entry";
        Correction: Record "Capacity Ledger Entry";
        ItemEntry: Record "Item Ledger Entry";
        Response: JsonObject;
        Request: JsonObject;
        Row: JsonObject;
        Token: JsonToken;
        ItemCount: Integer;
        Before: Text;
        Raw: Text;
    begin
        Lib.Seed('X25REV', false, Order);
        PostTimeOnly(Order, TimeField, LanguageId);
        Original.SetRange("Order No.", Order."No.");
        Assert.AreEqual(1, Original.Count(), 'One time-only capacity entry.');
        Original.FindFirst();
        Assert.AreEqual(0, Original."Output Quantity", 'No output was posted.');
        ItemCount := ItemEntry.Count();
        Request := CapacityRequest(Order, Original."Entry No.");

        Before := Lib.Snapshot();
        Response := Data.Invoke("Message Type ori"::"Manufacturing.Output.Reverse", Request, LanguageId, false);
        Response.WriteTo(Raw);
        Assert.AreEqual('ConfirmationRequired', Data.TextValue(Response, 'code'), Raw);
        Assert.AreEqual('1', Data.TextValue(Response, 'expected'), 'The preview counts the one selected entry.');
        Assert.AreEqual(Before, Lib.Snapshot(), 'The preview posts nothing.');

        Request.Add('expectedCount', 1);
        Response := Data.Invoke("Message Type ori"::"Manufacturing.Output.Reverse", Request, LanguageId, false);
        Response.WriteTo(Raw);
        Assert.AreEqual('Success', Data.TextValue(Response, 'status'), Raw);
        Row := CapacityRow(Response);
        Response.Get('reversed', Token);
        Assert.AreEqual(0, Token.AsArray().Count(), 'No item entry is corrected.');
        Assert.AreEqual(Original."Entry No.", Data.NumberValue(Row, 'originalEntryNo'), 'The answer names the original capacity entry.');
        Correction.Get(Data.NumberValue(Row, 'newEntryNo'));
        Original.Get(Original."Entry No.");
        Assert.AreEqual(2, Original.Count(), 'One new capacity entry.');
        Assert.AreNotEqual(0, Original.Quantity, 'The fixture posted capacity time.');
        Assert.AreEqual(-Original.Quantity, Correction.Quantity, 'Negative capacity time.');
        Assert.AreEqual(-Original."Setup Time", Correction."Setup Time", 'Negative setup time.');
        Assert.AreEqual(-Original."Run Time", Correction."Run Time", 'Negative run time.');
        Assert.AreEqual(Original."Posting Date", Correction."Posting Date", 'Same posting date.');
        Assert.AreEqual(Original."Document No.", Correction."Document No.", 'Same document.');
        Assert.AreEqual(Original."Operation No.", Correction."Operation No.", 'Same operation.');
        Assert.AreEqual(Original."Dimension Set ID", Correction."Dimension Set ID", 'Same dimensions.');
        Assert.IsTrue(Original.Reversed, 'The original is marked Reversed.');
        Assert.IsTrue(Correction.Reversed, 'The correction is marked Reversed.');
        Assert.AreEqual(Correction."Entry No.", Original."Reversed by Entry No.", 'The original points to the correction.');
        Assert.AreEqual(Original."Entry No.", Correction."Reversed Entry No.", 'The correction points to the original.');
        Assert.AreEqual(ItemCount, ItemEntry.Count(), 'No item ledger entry is posted.');
        Line.Get(Order.Status, Order."No.", 10000);
        Assert.AreEqual(10, Line."Remaining Quantity", 'Remaining output is unchanged.');
        Lib.Cleanup('X25REV');
        Commit();
    end;

    [Test]
    procedure Issue107_LastOperationWithOutputSameAnswerBothCalls_1033()
    begin
        LastOperationWithOutput(1033, 'Reverse the last operation through its output item ledger entry.', 'For a last operation with output, reverse its output item entry');
    end;

    [Test]
    procedure Issue107_LastOperationWithOutputSameAnswerBothCalls_1039()
    begin
        LastOperationWithOutput(1039, 'Bakfærðu síðustu aðgerð í gegnum afkastafærslu vörunnar.', 'Fyrir síðustu aðgerð með afköstum skaltu bakfæra afkastafærslu vörunnar');
    end;

    local procedure LastOperationWithOutput(LanguageId: Integer; ExpectedError: Text; ExpectedNextStep: Text)
    var
        Order: Record "Production Order";
        Capacity: Record "Capacity Ledger Entry";
        Request: JsonObject;
        Preview: JsonObject;
        Confirmed: JsonObject;
    begin
        Lib.Seed('X25REV', false, Order);
        Lib.PostOrder(Order);
        Capacity.SetRange("Order No.", Order."No.");
        Capacity.FindFirst();
        Assert.AreNotEqual(0, Capacity."Output Quantity", 'The entry has output.');
        Request := CapacityRequest(Order, Capacity."Entry No.");
        Preview := Refusal("Message Type ori"::"Manufacturing.Output.Reverse", Request, 'PreconditionFailed', LanguageId);
        Request.Add('expectedCount', 1);
        Confirmed := Refusal("Message Type ori"::"Manufacturing.Output.Reverse", Request, 'PreconditionFailed', LanguageId);
        Assert.AreEqual(ExpectedError, Data.TextValue(Preview, 'error'), 'Translated refusal.');
        Assert.IsTrue(Data.TextValue(Preview, 'nextStep').Contains(ExpectedNextStep), Data.TextValue(Preview, 'nextStep'));
        Assert.AreEqual('capacityLedgerEntryNos', Data.TextValue(Preview, 'parameter'), 'Parameter unchanged.');
        Assert.AreEqual(Data.TextValue(Preview, 'error'), Data.TextValue(Confirmed, 'error'), 'Same refusal from both calls.');
        Assert.AreEqual(Data.TextValue(Preview, 'parameter'), Data.TextValue(Confirmed, 'parameter'), 'Same parameter from both calls.');
        Assert.AreEqual(Data.TextValue(Preview, 'nextStep'), Data.TextValue(Confirmed, 'nextStep'), 'Same next step from both calls.');
        Lib.Cleanup('X25REV');
        Commit();
    end;

    [Test]
    procedure Issue107_HelpStatesLastOperationTimeOnlyRule()
    var
        Contract: Interface "Msg Contract ori";
        Kind: Enum "Message Type ori";
        Parameters: JsonArray;
        Errors: JsonArray;
        Overview: Text;
        Notes: Text;
        Part: Text;
    begin
        Kind := Kind::"Manufacturing.Output.Reverse";
        Contract := Kind;
        Assert.IsTrue(Contract.GetParameters(Parameters), 'parameters');
        Assert.IsTrue(Contract.GetErrors(Errors), 'errors');
        Assert.IsTrue(Contract.GetOverview(Overview), 'overview');
        Assert.IsTrue(Contract.GetNotes(Notes), 'notes');
        Parameters.WriteTo(Part);
        Assert.IsTrue(Part.Contains('last-operation time posted without output'), Part);
        Assert.IsTrue(Part.Contains('last-operation capacity with output'), Part);
        Errors.WriteTo(Part);
        Assert.IsTrue(Part.Contains('last-operation capacity with output'), Part);
        Assert.IsTrue(Overview.Contains('last-operation capacity entries without output'), Overview);
        Assert.IsTrue(Notes.Contains('Last-operation time without output is reversed by its capacity entry.'), Notes);
    end;

    local procedure PostTimeOnly(Order: Record "Production Order"; TimeField: Text; LanguageId: Integer)
    var
        Line: JsonObject;
        Payload: JsonObject;
        Rows: JsonArray;
        Response: JsonObject;
        Raw: Text;
    begin
        Line.Add('type', 'workCenter');
        Line.Add('no', Order."No.");
        Line.Add('postingDate', Format(WorkDate(), 0, 9));
        Line.Add('documentNo', Order."No.");
        Line.Add(TimeField, 0.5);
        Line.Add('prodOrderNo', Order."No.");
        Line.Add('operationNo', '10');
        Rows.Add(Line);
        Payload.Add('lines', Rows);
        Payload.Add('expectedCount', 1);
        Response := Data.Invoke("Message Type ori"::"Manufacturing.CapacityJournal.Post", Payload, LanguageId, false);
        Response.WriteTo(Raw);
        Assert.AreEqual('Success', Data.TextValue(Response, 'status'), Raw);
        Commit();
    end;

    local procedure CapacityRequest(Order: Record "Production Order"; EntryNo: Integer): JsonObject
    var
        Result: JsonObject;
        Entries: JsonArray;
    begin
        Result.Add('prodOrderNo', Order."No.");
        Entries.Add(EntryNo);
        Result.Add('capacityLedgerEntryNos', Entries);
        exit(Result);
    end;

    [Test]
    procedure AC03_AC04_ConsumptionInvalidAndConfirmation()
    var
        Order: Record "Production Order";
        Request: JsonObject;
        Entries: JsonArray;
    begin
        Lib.Seed('X25REV', false, Order);
        Lib.PostOrder(Order);
        Refusal("Message Type ori"::"Manufacturing.Consumption.Reverse", Request, 'MissingParameter', 1033);
        Request := Lib.Request(Order, Lib.Original(Order, "Item Ledger Entry Type"::Output));
        Refusal("Message Type ori"::"Manufacturing.Consumption.Reverse", Request, 'InvalidParameterFormat', 1033);
        Request := Lib.Request(Order, Lib.Original(Order, "Item Ledger Entry Type"::Consumption));
        Request.Remove('expectedCount');
        Refusal("Message Type ori"::"Manufacturing.Consumption.Reverse", Request, 'ConfirmationRequired', 1039);
        Request.Add('expectedCount', 2);
        Refusal("Message Type ori"::"Manufacturing.Consumption.Reverse", Request, 'ConfirmationMismatch', 1033);
        Request.Add('capacityLedgerEntryNos', Entries);
        Refusal("Message Type ori"::"Manufacturing.Consumption.Reverse", Request, 'UnknownParameter', 1039);
        Request := Lib.Request(Order, 2147483647);
        Refusal("Message Type ori"::"Manufacturing.Consumption.Reverse", Request, 'RecordNotFound', 1033);
        Request := Lib.Request(Order, Lib.Original(Order, "Item Ledger Entry Type"::Consumption));
        Request.Add('no', 'X25OTHER');
        Refusal("Message Type ori"::"Manufacturing.Consumption.Reverse", Request, 'ConflictingIdentifiers', 1039);
        Lib.Cleanup('X25REV');
        Commit();
    end;

    [Test]
    procedure C1_OmitCommitRefusedBeforePosting()
    var
        Order: Record "Production Order";
        Entry: Record "Item Ledger Entry";
        Request: JsonObject;
        Response: JsonObject;
        Before: Integer;
    begin
        Lib.Seed('X25REV', false, Order);
        Lib.PostOrder(Order);
        Before := Entry.Count();
        Request := Lib.Request(Order, Lib.Original(Order, Entry."Entry Type"::Output));
        Response := Data.Invoke("Message Type ori"::"Manufacturing.Output.Reverse", Request, 1033, true);
        Data.AssertRefusal(Response, 'PreconditionFailed');
        Assert.AreEqual(Before, Entry.Count(), 'Omit Commit posts nothing.');
        Request := Lib.Request(Order, Lib.Original(Order, Entry."Entry Type"::Consumption));
        Response := Data.Invoke("Message Type ori"::"Manufacturing.Consumption.Reverse", Request, 1039, true);
        Data.AssertRefusal(Response, 'PreconditionFailed');
        Assert.AreEqual(Before, Entry.Count(), 'Omit Commit posts no consumption correction.');
        Lib.Cleanup('X25REV');
        Commit();
    end;

    [Test]
    procedure C2_PublicContractsValidateInBothLanguages()
    var
        Contracts: Codeunit "Msg Contract Mgt ori";
        Types: List of [Enum "Message Type ori"];
        Type: Enum "Message Type ori";
        ContractJson: JsonObject;
        English: Text;
        Icelandic: Text;
        SavedLanguage: Integer;
    begin
        SavedLanguage := GlobalLanguage();
        Types.Add("Message Type ori"::"Manufacturing.Output.Reverse");
        Types.Add("Message Type ori"::"Manufacturing.Consumption.Reverse");
        foreach Type in Types do begin
            GlobalLanguage(1033);
            Clear(ContractJson);
            Assert.IsTrue(Contracts.GetContract(Type, ContractJson), 'Public contract exists and its referenced operations are registered.');
            ContractJson.WriteTo(English);
            GlobalLanguage(1039);
            Clear(ContractJson);
            Assert.IsTrue(Contracts.GetContract(Type, ContractJson), 'Public Icelandic-session contract validates.');
            ContractJson.WriteTo(Icelandic);
            Assert.AreEqual(English, Icelandic, 'All chapter text stays English.');
            Assert.IsTrue(English.Contains('quantity is the capacity time'), 'Help states what capacity quantity measures.');
            Assert.IsTrue(English.Contains('originalEntryNo is 0 when Business Central could not identify the original capacity entry'), 'Help explains an unlinked correction.');
        end;
        GlobalLanguage(SavedLanguage);
    end;

    local procedure Refusal(Type: Enum "Message Type ori"; Request: JsonObject; Code: Text; LanguageId: Integer): JsonObject
    var
        Entry: Record "Item Ledger Entry";
        Capacity: Record "Capacity Ledger Entry";
        Response: JsonObject;
        MessageId: Guid;
        ItemCount: Integer;
        CapacityCount: Integer;
        CountsBefore: Text;
    begin
        CountsBefore := Lib.Snapshot();
        ItemCount := Entry.Count();
        CapacityCount := Capacity.Count();
        Commit();
        Response := Data.Invoke(Type, Request, LanguageId, false, MessageId);
        Data.AssertRefusal(Response, Code);
        Fixture.AssertLoggedError(MessageId, Code);
        AssertEntryTerminology(Response, Code, LanguageId);
        Assert.AreEqual(ItemCount, Entry.Count(), 'Refusal creates no item entry.');
        Assert.AreEqual(CapacityCount, Capacity.Count(), 'Refusal creates no capacity entry.');
        Assert.AreEqual(CountsBefore, Lib.Snapshot(), 'All ten posting and production table counts are unchanged.');
        exit(Response);
    end;

    local procedure AssertEntryTerminology(Response: JsonObject; Code: Text; LanguageId: Integer)
    var
        Expected: Text;
    begin
        case Code of
            'MissingParameter':
                if LanguageId = 1039 then
                    Expected := 'Sendu framleiðslupöntun og að minnsta kosti eina vöru- eða afkastafærslu.'
                else
                    Expected := 'Supply a production order and at least one ledger entry.';
            'RecordNotFound':
                if LanguageId = 1039 then
                    Expected := 'Framleiðslupöntunin eða valin vöru- eða afkastafærsla er ekki til.'
                else
                    Expected := 'The production order or selected ledger entry does not exist.';
            'ConfirmationRequired', 'ConfirmationMismatch':
                begin
                    // Foundation normally supplies its own confirmation envelope before the feature executes.
                    Expected := Data.TextValue(Response, 'error');
                    if LanguageId = 1039 then begin
                        Assert.IsTrue(Expected.Contains('valdar framleiðslufærslur') or Expected.Contains('valinna vöru- eða afkastafærslna'), 'Confirmation names production entries in Icelandic.');
                        Assert.IsFalse(Expected.Contains('fjárhags'), 'Confirmation never names the G/L ledger.');
                    end else
                        Assert.IsTrue(Expected.Contains('selected production ledger entries') or (Expected = 'Confirm the number of selected ledger entries with expectedCount.'), 'English confirmation retains the public entry terminology.');
                    Assert.AreEqual('1', Data.TextValue(Response, 'expected'), 'The confirmation still counts one selected entry.');
                    exit;
                end;
            else
                exit;
        end;
        Assert.AreEqual(Expected, Data.TextValue(Response, 'error'), 'Reversal names the applicable entries in the requested language.');
    end;

    /// <summary>Allows the native GUI-only confirmation during AL client tests; API calls never show it.</summary>
    [ConfirmHandler]
    procedure ConfirmNative(Question: Text[1024]; var Reply: Boolean)
    begin
        Reply := true;
    end;

    /// <summary>Consumes native GUI-only success notification during AL client tests.</summary>
    [MessageHandler]
    procedure MessageNative(MessageText: Text[1024])
    begin
    end;
}
