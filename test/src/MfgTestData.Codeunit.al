namespace Origo.Bifrost.Manufacturing.Test;

using Microsoft.Foundation.NoSeries;
using Microsoft.Inventory.Item;
using Microsoft.Manufacturing.Document;
using Microsoft.Manufacturing.ProductionBOM;
using Microsoft.Manufacturing.Routing;
using Microsoft.Manufacturing.Setup;
using Microsoft.Manufacturing.WorkCenter;
using Origo.Bifrost;
using System.Security.AccessControl;
using System.TestLibraries.Utilities;
using System.Utilities;

/// <summary>Creates isolated manufacturing fixtures and invokes the public dispatcher, never feature internals.</summary>
codeunit 97607 "Mfg Test Data ori"
{
    var
        Assert: Codeunit "Library Assert";

    /// <summary>Creates a number series for each planning status without modifying licence or consent state.</summary>
    /// <remarks>Create and Refresh commit, so their orders can outlive the test rollback: every series gets its own number range.</remarks>
    procedure SetupNumbering(Manual: Boolean)
    var
        Setup: Record "Manufacturing Setup";
        Series: Record "No. Series";
        SeriesLine: Record "No. Series Line";
        Utility: Codeunit "Library - Utility";
        Prefix: Code[10];
    begin
        Prefix := CopyStr('X' + DelChr(Format(CreateGuid(), 0, 4), '=', '-'), 1, 9) + 'N';
        Utility.CreateNoSeries(Series, true, Manual, false);
        Series.Rename(CopyStr('X' + Series.Code, 1, MaxStrLen(Series.Code)));
        Utility.CreateNoSeriesLine(SeriesLine, Series.Code, Prefix + '000001', Prefix + '999999');
        Setup.SetLoadFields("Planned Order Nos.", "Firm Planned Order Nos.");
        if not Setup.Get() then begin
            Setup.Init();
            Setup.Insert(true);
        end;
        Setup.Validate("Planned Order Nos.", Series.Code);
        Setup.Validate("Firm Planned Order Nos.", Series.Code);
        Setup.Modify(true);
    end;

    /// <summary>Deletes the production orders a test created for its own item; committed orders survive the test rollback.</summary>
    procedure CleanupOrders(ItemNo: Code[20])
    var
        ProductionOrder: Record "Production Order";
    begin
        ProductionOrder.SetRange("Source Type", ProductionOrder."Source Type"::Item);
        ProductionOrder.SetRange("Source No.", ItemNo);
        ProductionOrder.SetFilter(Status, '%1|%2', ProductionOrder.Status::Planned, ProductionOrder.Status::"Firm Planned");
        ProductionOrder.DeleteAll(true);
        // Released/Finished fixtures are bare headers inserted without lines; no native delete cascade applies.
        ProductionOrder.SetFilter(Status, '%1|%2', ProductionOrder.Status::Released, ProductionOrder.Status::Finished);
        ProductionOrder.DeleteAll(false);
        Commit();
        ProductionOrder.SetRange(Status);
        Assert.RecordIsEmpty(ProductionOrder);
    end;

    /// <summary>Creates an item with its own certified BOM, component and routing.</summary>
    procedure CreateManufacturedItem(var Item: Record Item)
    var
        ComponentItem: Record Item;
        Bom: Record "Production BOM Header";
        Routing: Record "Routing Header";
        RoutingLine: Record "Routing Line";
        Center: Record "Work Center";
        Inventory: Codeunit "Library - Inventory";
        Manufacturing: Codeunit "Library - Manufacturing";
    begin
        Inventory.CreateItem(ComponentItem);
        ComponentItem.Rename(CopyStr('X' + ComponentItem."No.", 1, MaxStrLen(ComponentItem."No.")));
        Manufacturing.CreateCertifiedProductionBOM(Bom, ComponentItem."No.", 2);
        Manufacturing.CreateWorkCenterWithCalendar(Center);
        Manufacturing.CalculateWorkCenterCalendar(Center, CalcDate('<-1Y>', WorkDate()), CalcDate('<1Y>', WorkDate()));
        Manufacturing.CreateRoutingHeader(Routing, Routing.Type::Serial);
        Manufacturing.CreateRoutingLine(Routing, RoutingLine, '', '10', RoutingLine.Type::"Work Center", Center."No.");
        RoutingLine.Validate("Run Time", 60);
        RoutingLine.Modify(true);
        Manufacturing.UpdateRoutingStatus(Routing, Routing.Status::Certified);
        Manufacturing.CreateItemManufacturing(Item, Item."Costing Method"::FIFO, 10, Item."Reordering Policy"::Order, Item."Flushing Method"::Backward, Routing."No.", Bom."No.");
        Item.Rename(CopyStr('X' + Item."No.", 1, MaxStrLen(Item."No.")));
    end;

    /// <summary>Creates a basic item for validation-only scenarios.</summary>
    procedure CreateItem(var Item: Record Item)
    var
        Inventory: Codeunit "Library - Inventory";
    begin
        Inventory.CreateItem(Item);
        Item.Rename(CopyStr('X' + Item."No.", 1, MaxStrLen(Item."No.")));
    end;

    /// <summary>Creates a native order fixture using BC validation.</summary>
    procedure CreateOrder(var ProductionOrder: Record "Production Order"; Item: Record Item; Status: Enum "Production Order Status")
    var
        Manufacturing: Codeunit "Library - Manufacturing";
    begin
        Manufacturing.CreateProductionOrder(ProductionOrder, Status, ProductionOrder."Source Type"::Item, Item."No.", 5);
    end;

    /// <summary>Builds the minimal Create payload.</summary>
    procedure CreateRequest(ItemNo: Code[20]): JsonObject
    var
        Request: JsonObject;
    begin
        Request.Add('sourceNo', ItemNo);
        Request.Add('quantity', 5);
        exit(Request);
    end;

    /// <summary>Dispatches through Foundation with explicit language and transaction mode.</summary>
    procedure Invoke(MessageType: Enum "Message Type ori"; Request: JsonObject; LanguageId: Integer; OmitCommit: Boolean): JsonObject
    var
        MessageId: Guid;
    begin
        exit(Invoke(MessageType, Request, LanguageId, OmitCommit, MessageId));
    end;

    /// <summary>Invokes the public dispatcher and returns the persisted message identity for log assertions.</summary>
    procedure Invoke(MessageType: Enum "Message Type ori"; Request: JsonObject; LanguageId: Integer; OmitCommit: Boolean; var MessageId: Guid): JsonObject
    var
        Dispatcher: Codeunit "Dispatcher ori";
        ResponseBlob: Codeunit "Temp Blob";
        Input: BigText;
        ResponseStream: InStream;
        RequestText: Text;
        ResponseText: Text;
        ContentType: Text[100];
        PreviousLanguage: Integer;
        TaskId: Guid;
        ResponseTime: Duration;
        Response: JsonObject;
    begin
        PreviousLanguage := GlobalLanguage();
        GlobalLanguage(LanguageId);
        Request.WriteTo(RequestText);
        Input.AddText(RequestText);
        // Native message types are an API surface: the public dispatcher is the user's entry point.
        // The BigText Execute overload uses setup language; use the public explicit-language overload.
        Dispatcher.EnqueueAndProcess(MessageType, "Message Version ori"::"1.0", '', '', 'text/json', Input, TaskId, LanguageId, MessageId, ResponseBlob, ContentType, ResponseTime, OmitCommit);
        GlobalLanguage(PreviousLanguage);
        ResponseBlob.CreateInStream(ResponseStream, TextEncoding::UTF8);
        ResponseStream.ReadText(ResponseText);
        Assert.IsTrue(Response.ReadFrom(ResponseText), 'Dispatcher must return JSON.');
        exit(Response);
    end;

    /// <summary>Reads a required response string for assertions.</summary>
    procedure TextValue(Response: JsonObject; Name: Text): Text
    var
        Token: JsonToken;
    begin
        Assert.IsTrue(Response.Get(Name, Token), 'Missing response key: ' + Name);
        exit(Token.AsValue().AsText());
    end;

    /// <summary>Reads a required response numeric value.</summary>
    procedure NumberValue(Response: JsonObject; Name: Text): Decimal
    var
        Token: JsonToken;
    begin
        Assert.IsTrue(Response.Get(Name, Token), 'Missing response key: ' + Name);
        exit(Token.AsValue().AsDecimal());
    end;

    /// <summary>Asserts that the help response field list and the keys of a successful answer are the same set.</summary>
    procedure AssertHelpListsAnswerKeys(MessageTypeName: Text; Answer: JsonObject; LanguageId: Integer)
    var
        Request: JsonObject;
        Names: JsonArray;
        Help: JsonObject;
        Token: JsonToken;
        Field: JsonToken;
        Documented: List of [Text];
        AnswerKey: Text;
        NotListedMsg: Label '%1 help does not list the answer key %2, language %3.', Locked = true;
        NotAnsweredMsg: Label '%1 help lists %2, which the answer lacks, language %3.', Locked = true;
    begin
        Assert.AreEqual('Success', TextValue(Answer, 'status'), 'Only a successful answer is compared.');
        Names.Add(MessageTypeName);
        Request.Add('messageTypes', Names);
        Help := Invoke("Message Type ori"::"Help.Implementation.Get", Request, LanguageId, true);
        Help.Get('result', Token);
        Token.AsArray().Get(0, Token);
        Token.AsObject().Get('response', Token);
        Token.AsObject().Get('fields', Token);
        foreach Field in Token.AsArray() do
            Documented.Add(TextValue(Field.AsObject(), 'name'));
        foreach AnswerKey in Answer.Keys() do
            Assert.IsTrue(Documented.Contains(AnswerKey), StrSubstNo(NotListedMsg, MessageTypeName, AnswerKey, LanguageId));
        foreach AnswerKey in Documented do
            Assert.IsTrue(Answer.Contains(AnswerKey), StrSubstNo(NotAnsweredMsg, MessageTypeName, AnswerKey, LanguageId));
    end;

    /// <summary>Asserts a structured refusal with next-step guidance.</summary>
    procedure AssertRefusal(Response: JsonObject; Code: Text)
    begin
        Assert.AreEqual('Error', TextValue(Response, 'status'), 'Expected a refusal.');
        Assert.AreEqual(Code, TextValue(Response, 'code'), 'Unexpected error code.');
        Assert.AreNotEqual('', TextValue(Response, 'error'), 'Refusal must explain the problem.');
        if Code <> 'MultipleErrors' then
            Assert.AreNotEqual('', TextValue(Response, 'nextStep'), 'Refusal must offer recovery guidance.');
        if Code = 'PermissionDenied' then
            AssertAssignableSets(Response);
    end;

    /// <summary>Asserts that an administrator can assign every permission set the answer names.</summary>
    procedure AssertAssignableSets(Response: JsonObject)
    var
        ResponseText: Text;
        SetName: Text;
    begin
        Response.WriteTo(ResponseText);
        foreach SetName in NamedPermissionSets(ResponseText) do
            Assert.IsTrue(IsAssignableSet(SetName), 'An administrator cannot assign ''' + SetName + '''. Text: ' + ResponseText);
    end;

    /// <summary>Returns every "BIFROST ... ori" name in a text, each name once.</summary>
    procedure NamedPermissionSets(Content: Text) Names: List of [Text]
    var
        SetName: Text;
        Position: Integer;
        Length: Integer;
        StartTok: Label 'BIFROST ', Locked = true;
        EndTok: Label ' ori', Locked = true;
    begin
        Position := Content.IndexOf(StartTok);
        while Position > 0 do begin
            Content := Content.Substring(Position);
            Length := Content.IndexOf(EndTok);
            if Length = 0 then
                SetName := Content
            else
                SetName := Content.Substring(1, Length + StrLen(EndTok) - 1);
            if not Names.Contains(SetName) then
                Names.Add(SetName);
            Content := Content.Substring(StrLen(StartTok) + 1);
            Position := Content.IndexOf(StartTok);
        end;
    end;

    /// <summary>Returns true when the set exists and is assignable; a permission set extension is neither.</summary>
    procedure IsAssignableSet(SetName: Text): Boolean
    var
        PermissionSet: Record "Metadata Permission Set";
    begin
        if StrLen(SetName) > MaxStrLen(PermissionSet."Role ID") then
            exit(false);
        PermissionSet.SetRange("Role ID", CopyStr(SetName, 1, MaxStrLen(PermissionSet."Role ID")));
        PermissionSet.SetRange(Assignable, true);
        exit(not PermissionSet.IsEmpty());
    end;
}
