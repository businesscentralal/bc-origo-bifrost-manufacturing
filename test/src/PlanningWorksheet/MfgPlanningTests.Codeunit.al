namespace Origo.Bifrost.Manufacturing.Test;

using Microsoft.Inventory.Item;
using Microsoft.Inventory.Requisition;
using Microsoft.Inventory.Tracking;
using Microsoft.Manufacturing.Document;
using Microsoft.Sales.Document;
using Origo.Bifrost;
using System.TestLibraries.Utilities;

/// <summary>Issue 31: production carry-out creation, changes, skips, confirmation and all-or-nothing refusal.</summary>
codeunit 97685 "Mfg Planning Tests ori"
{
    Subtype = Test;
    TestPermissions = Disabled;

    var
        Lib: Codeunit "Mfg Planning Test Lib ori";
        Data: Codeunit "Mfg Test Data ori";
        Schedule: Codeunit "Mfg Schedule Test Lib ori";
        Assert: Codeunit "Library Assert";

    [Test]
    procedure AC01_CalculatedDemandCreatesRoutingAndComponents()
    var
        Item: Record Item;
        Sales: Record "Sales Header";
        Batch: Record "Requisition Wksh. Name";
        Line: Record "Requisition Line";
        Order: Record "Production Order";
        Component: Record "Prod. Order Component";
        Routing: Record "Prod. Order Routing Line";
        Demand: Codeunit "Mfg Demand Test Lib ori";
        Response: JsonObject;
        ItemNos: List of [Code[20]];
        LanguageId: Integer;
    begin
        // Story #31 AC01 | Time: WorkDate through +2M | Risk: native planning setup.
        foreach LanguageId in Languages() do begin
            Lib.CalculateDemand(Item, Sales, Batch, Line);
            Lib.Refusal(Lib.Request(Batch, -1), 'ConfirmationRequired', LanguageId);
            Lib.Refusal(Lib.Request(Batch, 99), 'ConfirmationMismatch', LanguageId);
            Response := Lib.Invoke(Lib.Request(Batch, 1), LanguageId);
            AssertSuccess(Response);
            Assert.AreEqual(1, Data.NumberValue(Response, 'carriedOutCount'), 'One eligible line was carried out.');
            Assert.IsFalse(Line.Get(Batch."Worksheet Template Name", Batch.Name, Line."Line No."), 'The consumed worksheet line is gone.');
            Order.SetRange("Source No.", Item."No.");
            Order.FindFirst();
            Assert.AreEqual(Order.Status::"Firm Planned", Order.Status, 'The default is Firm Planned.');
            Component.SetRange(Status, Order.Status);
            Component.SetRange("Prod. Order No.", Order."No.");
            Assert.IsFalse(Component.IsEmpty(), 'Planning components were transferred.');
            Routing.SetRange(Status, Order.Status);
            Routing.SetRange("Prod. Order No.", Order."No.");
            Assert.IsFalse(Routing.IsEmpty(), 'Planning routing was transferred.');
            Lib.CleanupWorksheet(Batch);
            Lib.CleanupItem(Item."No.");
            Clear(ItemNos);
            ItemNos.Add(Item."No.");
            Demand.Cleanup(Sales, ItemNos);
            Clear(Item);
            Clear(Sales);
            Clear(Batch);
            Line.Reset();
            Order.Reset();
        end;
    end;

    [Test]
    procedure AC02_AllChangeActionsKeepExistingStatus()
    var
        Item: Record Item;
        Order: Record "Production Order";
        Batch: Record "Requisition Wksh. Name";
        Line: Record "Requisition Line";
        Request: JsonObject;
        Response: JsonObject;
        Action: Enum "Action Message Type";
        SupportedActions: List of [Enum "Action Message Type"];
        LanguageId: Integer;
    begin
        // Story #31 AC02 | Time: WorkDate +12D | Risk: native quantity/date validations.
        SupportedActions.Add(Action::Reschedule);
        SupportedActions.Add(Action::"Change Qty.");
        SupportedActions.Add(Action::"Resched. & Chg. Qty.");
        foreach LanguageId in Languages() do
            foreach Action in SupportedActions do begin
                Lib.CreateRefreshedOrder(Item, Order);
                Lib.CreateWorksheet(Batch);
                Lib.CreateLine(Batch, Line, Item, 10000);
                if Action = Action::Reschedule then
                    Line.Quantity := Order.Quantity
                else
                    Line.Quantity := Order.Quantity + 1;
                Lib.ReferenceOrder(Line, Order, Action);
                Request := Lib.Request(Batch, 1);
                Request.Add('prodOrderStatus', 'Planned');
                Commit();
                Response := Lib.Invoke(Request, LanguageId);
                AssertSuccess(Response);
                Assert.AreEqual(1, Schedule.ArrayCount(Response, 'changedOrders'), 'A change snapshot is returned.');
                Order.Get(Order.Status, Order."No.");
                Assert.AreEqual(Order.Status::"Firm Planned", Order.Status, 'Status applies only to New.');
                Assert.AreEqual(Line.Quantity, Order.Quantity, 'The suggested quantity is applied.');
                Assert.AreEqual(Line."Due Date", Order."Due Date", 'The suggested date is applied.');
                Lib.CleanupWorksheet(Batch);
                Lib.CleanupItem(Item."No.");
            end;
    end;

    [Test]
    procedure AC03_AC04_SkipCancelOtherAndUnaccepted()
    var
        Item: Record Item;
        Order: Record "Production Order";
        OrderLine: Record "Prod. Order Line";
        Batch: Record "Requisition Wksh. Name";
        Line: Record "Requisition Line";
        Request: JsonObject;
        Response: JsonObject;
        Lines: JsonArray;
        LanguageId: Integer;
        Replenishment: Enum "Replenishment System";
        SupplySystems: List of [Enum "Replenishment System"];
        OrderLineCount: Integer;
    begin
        // Story #31 AC03/AC04 | Time: WorkDate +12D | Risk: None.
        SupplySystems.Add(Replenishment::Purchase);
        SupplySystems.Add(Replenishment::Transfer);
        SupplySystems.Add(Replenishment::Assembly);
        foreach LanguageId in Languages() do begin
            Lib.CreateRefreshedOrder(Item, Order);
            OrderLine.SetRange(Status, Order.Status);
            OrderLine.SetRange("Prod. Order No.", Order."No.");
            OrderLineCount := OrderLine.Count();
            Lib.CreateWorksheet(Batch);
            Lib.CreateLine(Batch, Line, Item, 10000);
            Lib.ReferenceOrder(Line, Order, Line."Action Message"::Cancel);
            Commit();
            Lib.Refusal(Lib.Request(Batch, 0), 'PreconditionFailed', LanguageId);
            foreach Replenishment in SupplySystems do begin
                Lib.CreateLine(Batch, Line, Item, 20000 + Replenishment.AsInteger() * 10000);
                Line."Replenishment System" := Replenishment;
                Line.Modify(true);
                Lines.Add(Line."Line No.");
            end;
            Lines.Add(10000);
            Lib.CreateLine(Batch, Line, Item, 80000);
            Line."Accept Action Message" := false;
            Line.Modify(true);
            Lines.Add(80000);
            Lib.CreateLine(Batch, Line, Item, 90000);
            Lines.Add(90000);
            Request := Lib.Request(Batch, 1);
            Request.Add('lineNos', Lines);
            Commit();
            Response := Lib.Invoke(Request, LanguageId);
            AssertSuccess(Response);
            Assert.AreEqual(5, Schedule.ArrayCount(Response, 'skipped'), 'Cancel, three non-production systems and unaccepted are skipped.');
            Assert.IsTrue(Line.Get(Batch."Worksheet Template Name", Batch.Name, 10000), 'Cancel stays in the worksheet.');
            Assert.IsTrue(Order.Get(Order.Status, Order."No."), 'Cancel keeps its referenced order.');
            Assert.AreEqual(OrderLineCount, OrderLine.Count(), 'Cancel keeps every referenced production line.');
            Lib.CleanupWorksheet(Batch);
            Lib.CleanupItem(Item."No.");
            Clear(Lines);
        end;
    end;

    [Test]
    procedure Issue108_RefusalListsSkippedLinesAsSuccessDoes()
    var
        Item: Record Item;
        Order: Record "Production Order";
        Batch: Record "Requisition Wksh. Name";
        Line: Record "Requisition Line";
        Request: JsonObject;
        Refused: JsonObject;
        Response: JsonObject;
        Lines: JsonArray;
        LanguageId: Integer;
        RefusedSkipped: Text;
    begin
        // Story #108 AC2 | Time: WorkDate +12D | Risk: None.
        foreach LanguageId in Languages() do begin
            Lib.CreateRefreshedOrder(Item, Order);
            Lib.CreateWorksheet(Batch);
            Lib.CreateLine(Batch, Line, Item, 10000);
            Line."Accept Action Message" := false;
            Line.Modify(true);
            Commit();
            Refused := Lib.Refusal(Lib.Request(Batch, -1), 'PreconditionFailed', LanguageId);
            Assert.AreEqual('[]', SkippedText(Refused), 'No accepted production line: skipped is empty.');

            Lib.CreateLine(Batch, Line, Item, 20000);
            Line."Replenishment System" := Line."Replenishment System"::Purchase;
            Line.Modify(true);
            Lib.CreateLine(Batch, Line, Item, 30000);
            Lib.ReferenceOrder(Line, Order, Line."Action Message"::Cancel);
            Lines.Add(10000);
            Lines.Add(20000);
            Lines.Add(30000);
            Request := Lib.Request(Batch, -1);
            Request.Add('lineNos', Lines);
            Commit();
            Refused := Lib.Refusal(Request, 'PreconditionFailed', LanguageId);
            AssertNoneEligibleTexts(Refused, LanguageId);
            RefusedSkipped := SkippedText(Refused);
            AssertSkippedEntries(Refused, LanguageId);

            Lib.CreateLine(Batch, Line, Item, 40000);
            Lines.Add(40000);
            Request := Lib.Request(Batch, -1);
            Request.Add('lineNos', Lines);
            Commit();
            Refused := Lib.Refusal(Request, 'ConfirmationRequired', LanguageId);
            Assert.IsFalse(Refused.Contains('skipped'), 'The confirmation refusal is unchanged.');
            Request.Add('expectedCount', 1);
            Response := Lib.Invoke(Request, LanguageId);
            AssertSuccess(Response);
            Assert.AreEqual(SkippedText(Response), RefusedSkipped, 'The refusal lists the skipped lines exactly as the successful answer does.');

            Lines.Add(50000);
            Request := Lib.Request(Batch, -1);
            Request.Add('lineNos', Lines);
            Lib.CreateLine(Batch, Line, Item, 40000);
            Commit();
            Refused := Lib.Refusal(Request, 'RecordNotFound', LanguageId);
            Assert.IsFalse(Refused.Contains('skipped'), 'The missing line refusal is unchanged.');
            Lib.CleanupWorksheet(Batch);
            Lib.CleanupItem(Item."No.");
            Clear(Lines);
        end;
    end;

    [Test]
    procedure Clarification_ReleasedOnlyAndMixedRefuseBeforeConfirm()
    var
        Item: Record Item;
        Order: Record "Production Order";
        Batch: Record "Requisition Wksh. Name";
        Line: Record "Requisition Line";
        StatusLib: Codeunit "Mfg Status Test Lib ori";
        StatusResponse: JsonObject;
        Request: JsonObject;
        Lines: JsonArray;
        BeforeQuantity: Decimal;
        LanguageId: Integer;
    begin
        // Story #31 clarification 1 | Time: WorkDate | Risk: None.
        foreach LanguageId in Languages() do begin
            Lib.CreateRefreshedOrder(Item, Order);
            StatusResponse := StatusLib.ChangeStatus(Order, 'Released', 1, LanguageId);
            AssertSuccess(StatusResponse);
            StatusLib.ReadBack(StatusResponse, Order);
            BeforeQuantity := Order.Quantity;
            Lib.CreateWorksheet(Batch);
            Lib.CreateLine(Batch, Line, Item, 10000);
            Lib.ReferenceOrder(Line, Order, Line."Action Message"::"Change Qty.");
            Commit();
            Lib.Refusal(Lib.Request(Batch, -1), 'PreconditionFailed', LanguageId);
            Lib.CreateLine(Batch, Line, Item, 20000);
            Commit();
            Lib.Refusal(Lib.Request(Batch, 2), 'PreconditionFailed', LanguageId);
            Lines.Add(10000);
            Lines.Add(20000);
            Request := Lib.Request(Batch, 2);
            Request.Add('lineNos', Lines);
            StatusResponse := Lib.Refusal(Request, 'PreconditionFailed', LanguageId);
            Assert.IsFalse(StatusResponse.Contains('skipped'), 'The Released order refusal is unchanged.');
            Order.Get(Order.Status, Order."No.");
            Assert.AreEqual(BeforeQuantity, Order.Quantity, 'Released quantity remains unchanged.');
            Lib.CleanupWorksheet(Batch);
            Lib.CleanupItem(Item."No.");
            Clear(Lines);
        end;
    end;

    [Test]
    procedure Clarification_LaterLineFailureRollsBackEarlierChanges()
    var
        Item: Record Item;
        Order: Record "Production Order";
        Batch: Record "Requisition Wksh. Name";
        Line: Record "Requisition Line";
        BeforeQuantity: Decimal;
        BeforeDue: Date;
        LanguageId: Integer;
    begin
        // Story #31 clarification 4 | Time: WorkDate +12D | Risk: late native item lookup must fail.
        foreach LanguageId in Languages() do begin
            Lib.CreateRefreshedOrder(Item, Order);
            BeforeQuantity := Order.Quantity;
            BeforeDue := Order."Due Date";
            Lib.CreateWorksheet(Batch);
            Lib.CreateLine(Batch, Line, Item, 10000);
            Line.Quantity := Order.Quantity + 1;
            Lib.ReferenceOrder(Line, Order, Line."Action Message"::"Resched. & Chg. Qty.");
            Lib.CreateLine(Batch, Line, Item, 20000);
            Line."No." := CopyStr(DelChr(Format(CreateGuid(), 0, 4), '=', '-'), 1, 20);
            Line.Modify(false);
            Commit();
            Lib.Refusal(Lib.Request(Batch, 2), 'PreconditionFailed', LanguageId);
            Order.Get(Order.Status, Order."No.");
            Assert.AreEqual(BeforeQuantity, Order.Quantity, 'The earlier quantity change rolled back.');
            Assert.AreEqual(BeforeDue, Order."Due Date", 'The earlier date change rolled back.');
            Assert.IsTrue(Line.Get(Batch."Worksheet Template Name", Batch.Name, 10000), 'The earlier worksheet removal rolled back.');
            Line.Get(Batch."Worksheet Template Name", Batch.Name, 20000);
            Line."No." := Item."No.";
            Line.Modify(false);
            Lib.CleanupWorksheet(Batch);
            Lib.CleanupItem(Item."No.");
        end;
    end;

    [Test]
    procedure C1_SelectionAndParameterRefusals()
    var
        Item: Record Item;
        Batch: Record "Requisition Wksh. Name";
        Line: Record "Requisition Line";
        Request: JsonObject;
        Lines: JsonArray;
        LanguageId: Integer;
    begin
        // Story #31 C1/clarification 2 | Time: WorkDate | Risk: None.
        foreach LanguageId in Languages() do begin
            Lib.CreateItem(Item);
            Lib.CreateWorksheet(Batch);
            Lib.CreateLine(Batch, Line, Item, 10000);
            Commit();
            Request := Lib.Request(Batch, 1);
            Request.Remove('worksheetTemplateName');
            Lib.Refusal(Request, 'MissingParameter', LanguageId);
            Request := Lib.Request(Batch, 1);
            Request.Add('unknown', true);
            Lib.Refusal(Request, 'UnknownParameter', LanguageId);
            Request := Lib.Request(Batch, 1);
            Request.Add('lineNos', Lines);
            Lib.Refusal(Request, 'InvalidParameter', LanguageId);
            Lines.Add(0);
            Request.Replace('lineNos', Lines);
            Lib.Refusal(Request, 'InvalidParameterFormat', LanguageId);
            Clear(Lines);
            Lines.Add(1.5);
            Request.Replace('lineNos', Lines);
            Lib.Refusal(Request, 'InvalidParameterFormat', LanguageId);
            Request.Replace('lineNos', '10000');
            Lib.Refusal(Request, 'InvalidParameterFormat', LanguageId);
            Request.Replace('lineNos', true);
            Lib.Refusal(Request, 'InvalidParameterFormat', LanguageId);
            Clear(Lines);
            Lines.Add(-1);
            Request.Replace('lineNos', Lines);
            Lib.Refusal(Request, 'InvalidParameterFormat', LanguageId);
            Clear(Lines);
            Lines.Add('10000');
            Request.Replace('lineNos', Lines);
            Lib.Refusal(Request, 'InvalidParameterFormat', LanguageId);
            Clear(Lines);
            Lines.Add(true);
            Request.Replace('lineNos', Lines);
            Lib.Refusal(Request, 'InvalidParameterFormat', LanguageId);
            Clear(Lines);
            Lines.Add(99999);
            Request.Replace('lineNos', Lines);
            Lib.Refusal(Request, 'RecordNotFound', LanguageId);
            Request := Lib.Request(Batch, 1);
            Request.Add('prodOrderStatus', 'Released');
            Lib.Refusal(Request, 'InvalidParameter', LanguageId);
            Request.Replace('prodOrderStatus', 3);
            Lib.Refusal(Request, 'InvalidParameterFormat', LanguageId);
            Request := Lib.Request(Batch, 1);
            Request.Replace('expectedCount', '1');
            Lib.Refusal(Request, 'InvalidParameterFormat', LanguageId);
            Request.Replace('expectedCount', true);
            Lib.Refusal(Request, 'InvalidParameterFormat', LanguageId);
            Request.Replace('expectedCount', -1);
            Lib.Refusal(Request, 'ConfirmationMismatch', LanguageId);
            Request.Replace('expectedCount', 0);
            Lib.Refusal(Request, 'ConfirmationMismatch', LanguageId);
            Request := Lib.Request(Batch, 1);
            Request.Replace('journalBatchName', 'MISSING');
            Lib.Refusal(Request, 'RecordNotFound', LanguageId);
            Request := Lib.Request(Batch, 1);
            Request.Replace('journalBatchName', '');
            Lib.Refusal(Request, 'MissingParameter', LanguageId);
            Request := Lib.Request(Batch, 1);
            Request.Replace('worksheetTemplateName', true);
            Lib.Refusal(Request, 'InvalidParameterFormat', LanguageId);
            Request := Lib.Request(Batch, 1);
            Request.Replace('worksheetTemplateName', '12345678901');
            Lib.Refusal(Request, 'InvalidParameter', LanguageId);
            Request := Lib.Request(Batch, 1);
            Lib.Refusal(Request, 'PreconditionFailed', LanguageId, true);
            Lib.CleanupWorksheet(Batch);
            Lib.CleanupItem(Item."No.");
            Clear(Lines);
        end;
    end;

    [Test]
    procedure Clarification_DuplicatesCountOnceAndPlannedNew()
    var
        Item: Record Item;
        Batch: Record "Requisition Wksh. Name";
        Line: Record "Requisition Line";
        Order: Record "Production Order";
        Request: JsonObject;
        Response: JsonObject;
        Lines: JsonArray;
        LanguageId: Integer;
    begin
        // Story #31 clarification 2/AC05 | Time: WorkDate +12D | Risk: None.
        foreach LanguageId in Languages() do begin
            Lib.CreateItem(Item);
            Lib.CreateWorksheet(Batch);
            Lib.CreateLine(Batch, Line, Item, 10000);
            Lines.Add(10000);
            Lines.Add(10000);
            Request := Lib.Request(Batch, 1);
            Request.Add('lineNos', Lines);
            Request.Add('prodOrderStatus', 'Planned');
            Commit();
            Response := Lib.Invoke(Request, LanguageId);
            AssertSuccess(Response);
            Assert.AreEqual(1, Data.NumberValue(Response, 'carriedOutCount'), 'Duplicates count once.');
            Order.SetRange("Source No.", Item."No.");
            Order.FindFirst();
            Assert.AreEqual(Order.Status::Planned, Order.Status, 'Explicit Planned is honored for New.');
            Lib.CleanupWorksheet(Batch);
            Lib.CleanupItem(Item."No.");
            Order.Reset();
            Clear(Lines);
        end;
    end;

    [Test]
    procedure C2_HelpChaptersStayEnglishAndDiscoveryIsLocalized()
    var
        Discovery: Interface "Msg Interface ori";
        Contract: Interface "Msg Contract ori";
        Request: JsonObject;
        English: JsonObject;
        Icelandic: JsonObject;
        Token: JsonToken;
        Entry: JsonToken;
        Names: JsonArray;
        Chapters: List of [Text];
        Chapter: Text;
        BeforeLanguage: Integer;
        EnglishText: Text;
        IcelandicText: Text;
    begin
        // Story #31 C2 | Time: none | Risk: translation generation.
        Names.Add('Manufacturing.PlanningWorksheet.CarryOut');
        Request.Add('messageTypes', Names);
        English := Data.Invoke("Message Type ori"::"Help.Implementation.Get", Request, 1033, true);
        Icelandic := Data.Invoke("Message Type ori"::"Help.Implementation.Get", Request, 1039, true);
        English.Get('result', Token);
        Token.AsArray().Get(0, Entry);
        English := Entry.AsObject();
        Icelandic.Get('result', Token);
        Token.AsArray().Get(0, Entry);
        Icelandic := Entry.AsObject();
        Chapters := 'envelope|target|parameters|response|errors|effect|related|workflow|examples|overview|notes'.Split('|');
        foreach Chapter in Chapters do begin
            Assert.IsTrue(English.Get(Chapter, Token), 'Missing English chapter ' + Chapter);
            Token.WriteTo(EnglishText);
            Assert.IsTrue(Icelandic.Get(Chapter, Token), 'Missing Icelandic chapter ' + Chapter);
            Token.WriteTo(IcelandicText);
            Assert.AreEqual(EnglishText, IcelandicText, 'Help chapter stays English: ' + Chapter);
            Assert.IsFalse(LowerCase(EnglishText).Contains('message type'), 'No implementation terminology in public help.');
        end;
        BeforeLanguage := GlobalLanguage();
        Discovery := "Message Type ori"::"Manufacturing.PlanningWorksheet.CarryOut";
        GlobalLanguage(1033);
        EnglishText := Discovery.GetDescription();
        GlobalLanguage(1039);
        IcelandicText := Discovery.GetDescription();
        GlobalLanguage(BeforeLanguage);
        Assert.AreNotEqual(EnglishText, IcelandicText, 'Discovery is localized.');
        Contract := "Message Type ori"::"Manufacturing.PlanningWorksheet.CarryOut";
        Clear(English);
        Contract.GetEffect(English);
        Assert.AreEqual('write', Data.TextValue(English, 'effect'), 'Carry out is a committing write.');
    end;

    local procedure SkippedText(Response: JsonObject) Result: Text
    var
        Token: JsonToken;
    begin
        Assert.IsTrue(Response.Get('skipped', Token), 'The answer must contain skipped.');
        Token.WriteTo(Result);
    end;

    local procedure AssertNoneEligibleTexts(Response: JsonObject; LanguageId: Integer)
    var
        ExpectedError: Text;
        ExpectedNextStep: Text;
    begin
        ExpectedError := 'No eligible production suggestions were selected. Nothing was changed.';
        ExpectedNextStep := 'Review skipped entries, accept supported production suggestions and retry.';
        if LanguageId = 1039 then begin
            ExpectedError := 'Engar gildar framleiðslutillögur voru valdar. Engu var breytt.';
            ExpectedNextStep := 'Farðu yfir slepptar færslur, samþykktu studdar framleiðslutillögur og reyndu aftur.';
        end;
        Assert.AreEqual(ExpectedError, Data.TextValue(Response, 'error'), 'The error text is unchanged.');
        Assert.AreEqual(ExpectedNextStep, Data.TextValue(Response, 'nextStep'), 'The next step is unchanged.');
    end;

    local procedure AssertSkippedEntries(Response: JsonObject; LanguageId: Integer)
    var
        Token: JsonToken;
        Entry: JsonToken;
        ReasonCodes: List of [Text];
        Reasons: List of [Text];
        Index: Integer;
    begin
        ReasonCodes := 'notAccepted|notProduction|unsupportedAction'.Split('|');
        if LanguageId = 1039 then
            Reasons := 'Tillagan er ekki samþykkt.|Tillagan endurnýjar ekki framleiðslupöntun.|Afturköllun og óstuddar tillögur eru undanskildar því varðveita verður framleiðslupantanir og línur.'.Split('|')
        else
            Reasons := 'The suggestion is not accepted.|The suggestion does not replenish a production order.|Cancel and unsupported suggestions are excluded because production orders and lines must be kept.'.Split('|');
        Response.Get('skipped', Token);
        Assert.AreEqual(3, Token.AsArray().Count(), 'Every skipped line is listed once.');
        for Index := 1 to 3 do begin
            Token.AsArray().Get(Index - 1, Entry);
            Assert.AreEqual(Format(Index * 10000, 0, 9), Data.TextValue(Entry.AsObject(), 'lineNo'), 'Line number.');
            Assert.AreEqual(ReasonCodes.Get(Index), Data.TextValue(Entry.AsObject(), 'reasonCode'), 'Reason code.');
            Assert.AreEqual(Reasons.Get(Index), Data.TextValue(Entry.AsObject(), 'reason'), 'Translated reason.');
            Assert.AreNotEqual('', Data.TextValue(Entry.AsObject(), 'nextStep'), 'Every skipped line has a next step.');
        end;
    end;

    local procedure Languages(): List of [Integer]
    var
        Result: List of [Integer];
    begin
        Result.Add(1033);
        Result.Add(1039);
        exit(Result);
    end;

    local procedure AssertSuccess(Response: JsonObject)
    var
        Raw: Text;
    begin
        Response.WriteTo(Raw);
        Assert.AreEqual('Success', Data.TextValue(Response, 'status'), Raw);
    end;
}
