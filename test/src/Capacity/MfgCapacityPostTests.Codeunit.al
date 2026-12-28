namespace Origo.Bifrost.Manufacturing.Test;

using Microsoft.Finance.GeneralLedger.Setup;
using Microsoft.Inventory.Journal;
using Microsoft.Inventory.Ledger;
using Microsoft.Manufacturing.Capacity;
using Microsoft.Manufacturing.Document;
using Microsoft.Manufacturing.MachineCenter;
using Microsoft.Manufacturing.Setup;
using Microsoft.Manufacturing.WorkCenter;
using Origo.Bifrost;
using System.TestLibraries.Security.AccessControl;
using System.TestLibraries.Utilities;

/// <summary>Issue 30 Post acceptance and atomicity through the public dispatcher, in both languages.</summary>
codeunit 97674 "Mfg Capacity Post Tests ori"
{
    Subtype = Test;
    TestPermissions = Disabled;

    var
        Fixture: Codeunit "Mfg Capacity Test Lib ori";
        LogFixture: Codeunit "Mfg Reopen Fixture ori";
        Data: Codeunit "Mfg Test Data ori";
        Assert: Codeunit "Library Assert";
        PrefixTok: Label 'X30CAPT', Locked = true;
        RuleTok: Label 'This message type posts only lines linked to a Released production order, stop-time-only lines included.', Locked = true;

    [Test]
    procedure CleanupKeepsUnrelatedRegisters()
    var
        Registers: Codeunit "Mfg Register Test Lib ori";
    begin
        // Story #98, AC4: the capacity fixture cleanup owns registers by their capacity entries.
        Fixture.Seed(PrefixTok, false);
        Registers.EnableAutomaticCostPosting();
        Success(Invoke(Request(LinkedLine(false)), 1033));
        Registers.PlantUnrelatedRegisters(PrefixTok);
        Fixture.Cleanup(PrefixTok);
        Registers.AssertOnlyOwnRegistersRemoved();
    end;

    [Test]
    procedure AC02_UnlinkedFallbackBothCentersAndLanguages()
    begin
        // Ruling 7912908731 point 6: native unlinked refusal occurred twice; no third posting attempt.
        Fixture.Seed(PrefixTok, false);
        Refuse(Request(UnlinkedLine(false)), 'PreconditionFailed');
        Refuse(Request(UnlinkedLine(true)), 'PreconditionFailed');
        CheckUnlinkedReason(Request(UnlinkedLine(false)), 1033, 'only lines linked to a Released production order');
        CheckUnlinkedReason(Request(UnlinkedLine(true)), 1039, 'aðeins línur sem tengjast útgefinni framleiðslupöntun');
        Fixture.Cleanup(PrefixTok);
    end;

    [Test]
    procedure PublishedContractStatesLinkedOnlyRule()
    var
        Contract: Interface "Msg Contract ori";
        Kind: Enum "Message Type ori";
        Parameters: JsonArray;
        Errors: JsonArray;
        Overview: Text;
        Notes: Text;
        Part: Text;
        Published: Text;
    begin
        // #75: the help states the message type's own rule and never gives the BC version or a test-data failure as the reason.
        Kind := Kind::"Manufacturing.CapacityJournal.Post";
        Contract := Kind;
        Assert.IsTrue(Contract.GetParameters(Parameters), 'parameters');
        Assert.IsTrue(Contract.GetErrors(Errors), 'errors');
        Assert.IsTrue(Contract.GetOverview(Overview), 'overview');
        Assert.IsTrue(Contract.GetNotes(Notes), 'notes');
        Parameters.WriteTo(Part);
        Assert.IsTrue(Part.Contains(RuleTok), 'stopTime parameter states the rule.');
        Published := Part;
        Errors.WriteTo(Part);
        Assert.IsTrue(Part.Contains(RuleTok), 'PreconditionFailed entry states the rule.');
        Published += Part;
        Assert.IsTrue(Overview.Contains('only lines linked to a Released production order'), 'Overview states the rule.');
        Assert.IsTrue(Notes.Contains(RuleTok), 'Notes state the rule.');
        Published += Overview + Notes;
        foreach Part in 'BC version|Business Central version|unavailable|verification|posting group'.Split('|') do
            Assert.IsFalse(Published.Contains(Part), 'Help must not give this as the reason: ' + Part);
    end;

    local procedure CheckUnlinkedReason(Payload: JsonObject; LanguageId: Integer; Expected: Text)
    var
        Response: JsonObject;
        Reason: Text;
    begin
        Response := Invoke(Payload, LanguageId);
        Data.AssertRefusal(Response, 'PreconditionFailed');
        Reason := Data.TextValue(Response, 'error');
        Assert.IsTrue(Reason.Contains(Expected), 'Reason states the rule: ' + Reason);
        Assert.IsFalse(Reason.Contains('Business Central'), 'Reason does not blame the version: ' + Reason);
        Assert.AreEqual('lines[0].prodOrderNo/operationNo', Data.TextValue(Response, 'parameter'), 'Parameter unchanged.');
        Assert.IsTrue(Data.TextValue(Response, 'nextStep').Contains('Manufacturing.ProductionJournal.Post'), 'Next step unchanged.');
    end;

    [Test]
    procedure AC02_LinkedSetupRunAndScrapBothLanguages()
    begin
        CheckLinked(false);
        CheckLinked(true);
    end;

    local procedure CheckLinked(IsMachine: Boolean)
    var
        Entry: Record "Capacity Ledger Entry";
        Line: JsonObject;
        Response: JsonObject;
        Payload: JsonObject;
        Languages: List of [Integer];
        LanguageId: Integer;
    begin
        Fixture.Seed(PrefixTok, IsMachine);
        Languages.Add(1033);
        Languages.Add(1039);
        foreach LanguageId in Languages do begin
            Line := LinkedLine(IsMachine);
            Line.Add('scrapQuantity', 0.25);
            Line.Add('routingReferenceNo', 10000);
            Payload := Request(Line);
            // The document number is asserted below, so the second posting is an explicit repeat (#80).
            Payload.Add('repeatAfterEntryNo', LastOrderEntryNo());
            Response := Invoke(Payload, LanguageId);
            Success(Response);
            Assert.AreEqual(1, Data.NumberValue(Response, 'capacityEntriesPosted'), 'One native linked capacity entry.');
        end;
        Entry.SetRange("Order No.", PrefixTok);
        Assert.AreEqual(2, Entry.Count(), 'One entry per request.');
        Entry.FindSet();
        repeat
            Assert.AreEqual(0.25, Entry."Setup Time", 'Native setup time.');
            Assert.AreEqual(0.5, Entry."Run Time", 'Native run time.');
            Assert.AreEqual(0.25, Entry."Scrap Quantity", 'Native scrap quantity.');
            Assert.AreEqual(WorkDate(), Entry."Posting Date", 'Requested date.');
            Assert.AreEqual(PrefixTok, Entry."Document No.", 'Requested document number.');
        until Entry.Next() = 0;
        Fixture.Cleanup(PrefixTok);
    end;

    [Test]
    procedure AC02_ConfirmationsAndUnlinkedRefusals()
    var
        Line: JsonObject;
        Payload: JsonObject;
        Name: Text;
    begin
        Fixture.Seed(PrefixTok, false);
        Payload := Request(StopLine(false));
        Payload.Remove('expectedCount');
        Refuse(Payload, 'ConfirmationRequired');
        Payload.Add('expectedCount', 0);
        Refuse(Payload, 'ConfirmationMismatch');
        Payload.Replace('expectedCount', -1);
        Refuse(Payload, 'InvalidParameterFormat');
        Payload.Replace('expectedCount', '1');
        Refuse(Payload, 'InvalidParameterFormat');
        Payload.Replace('expectedCount', 1.5);
        Refuse(Payload, 'InvalidParameterFormat');
        foreach Name in 'setupTime|runTime|scrapQuantity'.Split('|') do begin
            Line := UnlinkedLine(false);
            Line.Add(Name, 1);
            Refuse(Request(Line), 'PreconditionFailed');
            Line.Remove('stopTime');
            Refuse(Request(Line), 'PreconditionFailed');
        end;
        Fixture.Cleanup(PrefixTok);
    end;

    [Test]
    procedure C1_StrictEnvelopeAndRequiredLineFields()
    var
        Line: JsonObject;
        Payload: JsonObject;
        Rows: JsonArray;
        Name: Text;
    begin
        Fixture.Seed(PrefixTok, false);
        Refuse(Payload, 'MissingParameter');
        Payload.Add('lines', Rows);
        Refuse(Payload, 'InvalidParameterFormat');
        Payload.Replace('lines', 'wrong');
        Refuse(Payload, 'InvalidParameterFormat');
        Rows.Add(true);
        Payload.Replace('lines', Rows);
        Refuse(Payload, 'InvalidParameterFormat');
        Payload := Request(StopLine(false));
        Payload.Add('unexpected', true);
        Refuse(Payload, 'UnknownParameter');
        Line := StopLine(false);
        Line.Add('unexpected', true);
        Refuse(Request(Line), 'UnknownParameter');
        foreach Name in 'type|no|postingDate'.Split('|') do begin
            Line := StopLine(false);
            Line.Remove(Name);
            Refuse(Request(Line), 'MissingParameter');
        end;
        Line := StopLine(false);
        Line.Replace('type', 'invalid');
        Refuse(Request(Line), 'InvalidParameterFormat');
        Line := StopLine(false);
        Line.Replace('postingDate', '2026-02-30');
        Refuse(Request(Line), 'InvalidParameterFormat');
        Line.Replace('postingDate', '21.12.2026');
        Refuse(Request(Line), 'InvalidParameterFormat');
        Fixture.Cleanup(PrefixTok);
    end;

    [Test]
    procedure C1_EmptyTypeLengthAndNumericBoundaries()
    var
        Line: JsonObject;
        Name: Text;
        NullValue: JsonValue;
    begin
        Fixture.Seed(PrefixTok, false);
        foreach Name in 'type|no|postingDate|documentNo|prodOrderNo|operationNo|stopCode|systemId'.Split('|') do begin
            Line := StopLine(false);
            Line.Remove(Name);
            Line.Add(Name, '');
            Refuse(Request(Line), 'InvalidParameterFormat');
            Line.Replace(Name, true);
            Refuse(Request(Line), 'InvalidParameterFormat');
            Line.Replace(Name, PadStr('X', 39, 'X'));
            Refuse(Request(Line), 'InvalidParameterFormat');
        end;
        foreach Name in 'setupTime|runTime|stopTime|scrapQuantity'.Split('|') do begin
            Line := LinkedLine(false);
            Line.Remove(Name);
            Line.Add(Name, -0.01);
            Refuse(Request(Line), 'InvalidParameterFormat');
            Line.Replace(Name, '0.1');
            Refuse(Request(Line), 'InvalidParameterFormat');
            NullValue.SetValueToNull();
            Line.Replace(Name, NullValue);
            Refuse(Request(Line), 'InvalidParameterFormat');
        end;
        Line := StopLine(false);
        Line.Replace('stopTime', 0);
        Refuse(Request(Line), 'InvalidParameterFormat');
        Line.Remove('stopTime');
        Refuse(Request(Line), 'InvalidParameterFormat');
        Line := UnlinkedLine(false);
        Line.Add('routingReferenceNo', 0);
        Refuse(Request(Line), 'PreconditionFailed');
        Fixture.Cleanup(PrefixTok);
    end;

    [Test]
    procedure C1_SelectorsBlockedAndUnknownCenters()
    var
        Center: Record "Work Center";
        Machine: Record "Machine Center";
        Line: JsonObject;
        Response: JsonObject;
        Languages: List of [Integer];
        LanguageId: Integer;
        Pass: Integer;
        Id: Guid;
    begin
        Fixture.Seed(PrefixTok, false);
        Languages.Add(1033);
        Languages.Add(1039);
        for Pass := 1 to 2 do begin
            Fixture.Seed(PrefixTok, Pass = 2);
            Center.Get(PrefixTok);
            Machine.Get(PrefixTok + '-M');
            if Pass = 1 then
                Id := Center.SystemId
            else
                Id := Machine.SystemId;
            Line := StopLine(Pass = 2);
            Line.Add('systemId', Format(Id, 0, 4));
            Refuse(Request(Line), 'InvalidParameterFormat');
            Line.Replace('no', 'OTHER');
            Refuse(Request(Line), 'ConflictingIdentifiers');
            Line.Remove('no');
            foreach LanguageId in Languages do begin
                Line.Replace('documentNo', PrefixTok + Format(LanguageId, 0, 9));
                Response := Invoke(Request(Line), LanguageId);
                Success(Response);
            end;
            Line.Replace('systemId', Format(CreateGuid(), 0, 4));
            Refuse(Request(Line), 'RecordNotFound');
            Line.Replace('systemId', 'bad-guid');
            Refuse(Request(Line), 'InvalidParameterFormat');
        end;
        Line := StopLine(false);
        Line.Replace('no', 'MISSING');
        Refuse(Request(Line), 'RecordNotFound');
        Center.Blocked := true;
        Center.Modify();
        Refuse(Request(StopLine(false)), 'PreconditionFailed');
        Refuse(Request(StopLine(true)), 'PreconditionFailed');
        Center.Blocked := false;
        Center.Modify();
        Machine.Blocked := true;
        Machine.Modify();
        Refuse(Request(StopLine(true)), 'PreconditionFailed');
        Fixture.Cleanup(PrefixTok);
    end;

    [Test]
    procedure C1_LinkedOrderAndOperationRules()
    var
        Order: Record "Production Order";
        Line: JsonObject;
        Name: Text;
    begin
        Fixture.Seed(PrefixTok, false);
        foreach Name in 'prodOrderNo|operationNo'.Split('|') do begin
            Line := LinkedLine(false);
            Line.Remove(Name);
            Refuse(Request(Line), 'MissingParameter');
        end;
        Line := LinkedLine(false);
        Line.Replace('prodOrderNo', 'MISSING');
        Refuse(Request(Line), 'RecordNotFound');
        Line := LinkedLine(false);
        Line.Replace('operationNo', '99');
        Refuse(Request(Line), 'RecordNotFound');
        Line := LinkedLine(true);
        Refuse(Request(Line), 'PreconditionFailed');
        Line := LinkedLine(false);
        Line.Add('routingReferenceNo', 20000);
        Refuse(Request(Line), 'RecordNotFound');
        Line.Replace('routingReferenceNo', -1);
        Refuse(Request(Line), 'InvalidParameterFormat');
        Line.Replace('routingReferenceNo', '10000');
        Refuse(Request(Line), 'InvalidParameterFormat');
        Line.Replace('routingReferenceNo', 0.5);
        Refuse(Request(Line), 'InvalidParameterFormat');
        Order.Get(Order.Status::Released, PrefixTok);
        Order.Delete(false);
        Order.Status := Order.Status::"Firm Planned";
        Order.Insert(false);
        Refuse(Request(LinkedLine(false)), 'PreconditionFailed');
        Fixture.Cleanup(PrefixTok);
    end;

    [Test]
    procedure C1_RoutingReferenceDisambiguatesRepeatedOperation()
    var
        Routing: Record "Prod. Order Routing Line";
        OrderLine: Record "Prod. Order Line";
        Line: JsonObject;
        Response: JsonObject;
    begin
        Fixture.Seed(PrefixTok, false);
        Routing.Get(Routing.Status::Released, PrefixTok, 10000, PrefixTok, '10');
        Routing."Routing Reference No." := 20000;
        Routing.Insert();
        OrderLine.Get(OrderLine.Status::Released, PrefixTok, 10000);
        OrderLine."Line No." := 20000;
        OrderLine."Routing Reference No." := 20000;
        OrderLine.Insert();
        Line := LinkedLine(false);
        Refuse(Request(Line), 'ConflictingIdentifiers');
        Line.Add('routingReferenceNo', 20000);
        Commit();
        Response := Invoke(Request(Line), 1033);
        Success(Response);
        Line.Replace('documentNo', PrefixTok + '1039');
        Response := Invoke(Request(Line), 1039);
        Success(Response);
        Fixture.Cleanup(PrefixTok);
    end;

    [Test]
    procedure C1_StopCodesAndScrapOnly()
    var
        StopCode: Record Stop;
        Line: JsonObject;
        Response: JsonObject;
        LanguageId: Integer;
        Languages: List of [Integer];
    begin
        Fixture.Seed(PrefixTok, false);
        Line := LinkedLine(false);
        Line.Add('stopTime', 1);
        Refuse(Request(Line), 'MissingParameter');
        Line.Add('stopCode', 'MISSING');
        Refuse(Request(Line), 'RecordNotFound');
        StopCode.Get(PrefixTok);
        Line.Replace('stopCode', PrefixTok);
        Commit();
        Languages.Add(1033);
        Languages.Add(1039);
        foreach LanguageId in Languages do begin
            Line.Replace('documentNo', PrefixTok + Format(LanguageId, 0, 9));
            Response := Invoke(Request(Line), LanguageId);
            Success(Response);
        end;
        Line := LinkedLine(false);
        Line.Remove('setupTime');
        Line.Remove('runTime');
        Line.Add('scrapQuantity', 0.1);
        foreach LanguageId in Languages do begin
            Line.Replace('documentNo', PrefixTok + Format(LanguageId, 0, 9));
            Response := Invoke(Request(Line), LanguageId);
            Success(Response);
        end;
        StopCode.Delete();
        Fixture.Cleanup(PrefixTok);
    end;

    [Test]
    procedure C1_MixedValidityPostsNothing()
    var
        Rows: JsonArray;
        Line: JsonObject;
        Payload: JsonObject;
    begin
        Fixture.Seed(PrefixTok, false);
        Rows.Add(StopLine(false));
        Line := UnlinkedLine(false);
        Line.Add('setupTime', 1);
        Rows.Add(Line);
        Payload.Add('lines', Rows);
        Payload.Add('expectedCount', 2);
        Refuse(Payload, 'PreconditionFailed');
        Fixture.Cleanup(PrefixTok);
    end;

    [Test]
    procedure C1_NativePostingStageFailureRollsBackBothLines()
    var
        Fault: Codeunit "Mfg Capacity Post Fault ori";
        Rows: JsonArray;
        Payload: JsonObject;
    begin
        Fixture.Seed(PrefixTok, false);
        Rows.Add(StopLine(false));
        Rows.Add(StopLine(false));
        Payload.Add('lines', Rows);
        Payload.Add('expectedCount', 2);
        BindSubscription(Fault);
        RefuseWithText(Payload, 'BusinessCentralError', 'Injected capacity posting-stage rollback failure');
        UnbindSubscription(Fault);
        Fixture.Cleanup(PrefixTok);
    end;

    [Test]
    procedure C1_NativePostingPeriodRefusal()
    var
        Setup: Record "General Ledger Setup";
        OldDate: Date;
        Line: JsonObject;
    begin
        Fixture.Seed(PrefixTok, false);
        Setup.Get();
        OldDate := Setup."Allow Posting From";
        Setup."Allow Posting From" := WorkDate();
        Setup.Modify();
        Line := StopLine(false);
        Line.Replace('postingDate', Format(WorkDate() - 1, 0, 9));
        Refuse(Request(Line), 'BusinessCentralError');
        Setup."Allow Posting From" := OldDate;
        Setup.Modify();
        Fixture.Cleanup(PrefixTok);
    end;

    [Test]
    procedure AC05_ReadFullWithoutPostAndNoTokenDenied()
    var
        LowerPermissions: Codeunit "Library - Lower Permissions";
        Payload: JsonObject;
        Response: JsonObject;
        MessageId: Guid;
        Languages: List of [Integer];
        LanguageId: Integer;
        Pass: Integer;
        Before: Text;
    begin
        Fixture.Seed(PrefixTok, false);
        Payload := Request(StopLine(false));
        Languages.Add(1033);
        Languages.Add(1039);
        Before := Counts();
        for Pass := 1 to 3 do
            foreach LanguageId in Languages do begin
                LowerPermissions.SetExactPermissionSet('BIFROST API ori');
                LowerPermissions.AddPermissionSet('D365 BASIC');
                LowerPermissions.AddPermissionSet('D365 READ');
                LowerPermissions.AddPermissionSet('Mfg Cap NoGrant ori');
                if Pass = 1 then
                    LowerPermissions.AddPermissionSet('BIFROST Read ori');
                if Pass = 2 then
                    LowerPermissions.AddPermissionSet('BIFROST Mfg ori');
                Response := Data.Invoke("Message Type ori"::"Manufacturing.CapacityJournal.Post", Payload, LanguageId, false, MessageId);
                LowerPermissions.SetOutsideO365Scope();
                Data.AssertRefusal(Response, 'PermissionDenied');
                LogFixture.AssertLoggedError(MessageId, 'PermissionDenied');
                Assert.AreEqual(Before, Counts(), 'Denied posting changes no business table.');
            end;
        Fixture.Cleanup(PrefixTok);
    end;

    [Test]
    procedure C2_PostHelpEnglishDiscoveryLocalized()
    var
        Contract: Interface "Msg Contract ori";
        Discovery: Interface "Msg Discovery ori";
        Kind: Enum "Message Type ori";
        TextValue: Text;
        English: Text;
        Description: Text;
        PreviousLanguage: Integer;
    begin
        Kind := Kind::"Manufacturing.CapacityJournal.Post";
        Contract := Kind;
        Discovery := Kind;
        PreviousLanguage := GlobalLanguage();
        GlobalLanguage(1033);
        Assert.IsTrue(Contract.GetOverview(English), 'Overview exists.');
        Description := Discovery.GetSelectionDescription();
        GlobalLanguage(1039);
        Assert.IsTrue(Contract.GetOverview(TextValue), 'Overview exists in Icelandic session.');
        Assert.AreEqual(English, TextValue, 'Help stays English.');
        Assert.AreNotEqual(Description, Discovery.GetSelectionDescription(), 'Discovery translated.');
        GlobalLanguage(PreviousLanguage);
    end;

    [Test]
    procedure I80_ReplayRefusedInBothLanguages()
    var
        Line: JsonObject;
        IsMachine: Boolean;
        Pass: Integer;
    begin
        // The identical confirmed request posts once, whatever language the retry uses.
        for Pass := 1 to 2 do begin
            IsMachine := Pass = 2;
            Fixture.Seed(PrefixTok, IsMachine);
            Line := StopLine(IsMachine);
            Success(Invoke(Request(Line), 1033));
            CheckRepeat(Request(Line), 0, LastOrderEntryNo());
            Assert.AreEqual(1, OrderEntryCount(), 'One posting after the retries.');
            Fixture.Cleanup(PrefixTok);
        end;
    end;

    [Test]
    procedure I80_GeneratedDocumentNoIsIgnored()
    var
        Line: JsonObject;
    begin
        Fixture.Seed(PrefixTok, false);
        Line := LinkedLine(false);
        Line.Remove('documentNo');
        Success(Invoke(Request(Line), 1039));
        CheckRepeat(Request(Line), 0, LastOrderEntryNo());
        // A document number that no entry has makes it another posting.
        Line.Add('documentNo', PrefixTok);
        Success(Invoke(Request(Line), 1033));
        Assert.AreEqual(2, OrderEntryCount(), 'Another document number is another posting.');
        Fixture.Cleanup(PrefixTok);
    end;

    [Test]
    procedure I80_StopAndRunLineIsOneRepeat()
    var
        Line: JsonObject;
    begin
        Fixture.Seed(PrefixTok, false);
        Line := StopLine(false);
        Line.Add('runTime', 0.25);
        Success(Invoke(Request(Line), 1033));
        Assert.AreEqual(2, OrderEntryCount(), 'Native posting creates a stop and a run entry.');
        CheckRepeat(Request(Line), 0, LastOrderEntryNo());
        Fixture.Cleanup(PrefixTok);
    end;

    [Test]
    procedure I80_RoundedBaseValuesAreCompared()
    var
        Line: JsonObject;
    begin
        // Business Central stores times rounded to five decimals.
        Fixture.Seed(PrefixTok, false);
        Line := LinkedLine(false);
        Line.Replace('runTime', 0.3333333);
        Success(Invoke(Request(Line), 1033));
        CheckRepeat(Request(Line), 0, LastOrderEntryNo());
        Fixture.Cleanup(PrefixTok);
    end;

    [Test]
    procedure I80_DifferentValuesPost()
    var
        Line: JsonObject;
        Name: Text;
        Expected: Integer;
    begin
        Fixture.Seed(PrefixTok, false);
        Success(Invoke(Request(LinkedLine(false)), 1033));
        Expected := 1;
        foreach Name in 'setupTime|runTime|scrapQuantity|postingDate|stopCode'.Split('|') do begin
            Line := LinkedLine(false);
            if Line.Contains(Name) then
                Line.Remove(Name);
            case Name of
                'postingDate':
                    Line.Add(Name, Format(WorkDate() + 1, 0, 9));
                'stopCode':
                    Line.Add(Name, PrefixTok);
                else
                    Line.Add(Name, 0.125);
            end;
            Success(Invoke(Request(Line), 1039));
            Expected += 1;
            Assert.AreEqual(Expected, OrderEntryCount(), 'A different value is another posting: ' + Name);
        end;
        Fixture.Cleanup(PrefixTok);
    end;

    [Test]
    procedure I80_RepeatAfterEntryNoPostsExactlyOnce()
    var
        Payload: JsonObject;
        FirstEntryNo: Integer;
    begin
        Fixture.Seed(PrefixTok, false);
        Payload := Request(StopLine(false));
        Payload.Add('repeatAfterEntryNo', 0);
        Success(Invoke(Payload, 1033));
        FirstEntryNo := LastOrderEntryNo();
        CheckRepeat(Payload, 0, FirstEntryNo);
        Payload.Replace('repeatAfterEntryNo', FirstEntryNo);
        Success(Invoke(Payload, 1039));
        Assert.AreEqual(2, OrderEntryCount(), 'The intentional repeat adds one posting.');
        Assert.IsTrue(LastOrderEntryNo() > FirstEntryNo, 'The new entry has a higher number.');
        CheckRepeat(Payload, 0, LastOrderEntryNo());
        Assert.AreEqual(2, OrderEntryCount(), 'The retried intentional repeat posts nothing.');
        Fixture.Cleanup(PrefixTok);
    end;

    [Test]
    procedure I80_RepeatAfterEntryNoInvalidValues()
    var
        Entry: Record "Capacity Ledger Entry";
        Payload: JsonObject;
        NullValue: JsonValue;
        LastEntryNo: Integer;
    begin
        Fixture.Seed(PrefixTok, false);
        Success(Invoke(Request(StopLine(false)), 1033));
        Entry.FindLast();
        LastEntryNo := Entry."Entry No.";
        Payload := Request(StopLine(false));
        Payload.Add('repeatAfterEntryNo', -1);
        RefuseRepeatAfter(Payload);
        Payload.Replace('repeatAfterEntryNo', 1.5);
        RefuseRepeatAfter(Payload);
        Payload.Replace('repeatAfterEntryNo', Format(LastEntryNo, 0, 9));
        RefuseRepeatAfter(Payload);
        Payload.Replace('repeatAfterEntryNo', '');
        RefuseRepeatAfter(Payload);
        Payload.Replace('repeatAfterEntryNo', true);
        RefuseRepeatAfter(Payload);
        NullValue.SetValueToNull();
        Payload.Replace('repeatAfterEntryNo', NullValue);
        RefuseRepeatAfter(Payload);
        Payload.Replace('repeatAfterEntryNo', LastEntryNo + 1);
        RefuseRepeatAfter(Payload);
        Payload.Replace('repeatAfterEntryNo', LastEntryNo);
        Success(Invoke(Payload, 1039));
        Fixture.Cleanup(PrefixTok);
    end;

    [Test]
    procedure I80_RepeatAfterEntryNoKeepsConfirmation()
    var
        Payload: JsonObject;
    begin
        Fixture.Seed(PrefixTok, false);
        Success(Invoke(Request(StopLine(false)), 1033));
        Payload := Request(StopLine(false));
        Payload.Add('repeatAfterEntryNo', LastOrderEntryNo());
        Payload.Remove('expectedCount');
        Refuse(Payload, 'ConfirmationRequired');
        Payload.Add('expectedCount', 2);
        Refuse(Payload, 'ConfirmationMismatch');
        Fixture.Cleanup(PrefixTok);
    end;

    [Test]
    procedure I80_RepeatAfterEntryNoKeepsPostingPermission()
    var
        LowerPermissions: Codeunit "Library - Lower Permissions";
        Payload: JsonObject;
        Response: JsonObject;
        MessageId: Guid;
        Languages: List of [Integer];
        LanguageId: Integer;
        Before: Text;
    begin
        Fixture.Seed(PrefixTok, false);
        Success(Invoke(Request(StopLine(false)), 1033));
        Payload := Request(StopLine(false));
        Payload.Add('repeatAfterEntryNo', LastOrderEntryNo());
        Languages.Add(1033);
        Languages.Add(1039);
        Before := Counts();
        Commit();
        foreach LanguageId in Languages do begin
            LowerPermissions.SetExactPermissionSet('BIFROST API ori');
            LowerPermissions.AddPermissionSet('D365 BASIC');
            LowerPermissions.AddPermissionSet('D365 READ');
            LowerPermissions.AddPermissionSet('Mfg Cap NoGrant ori');
            LowerPermissions.AddPermissionSet('BIFROST Mfg ori');
            Response := Data.Invoke("Message Type ori"::"Manufacturing.CapacityJournal.Post", Payload, LanguageId, false, MessageId);
            LowerPermissions.SetOutsideO365Scope();
            Data.AssertRefusal(Response, 'PermissionDenied');
            LogFixture.AssertLoggedError(MessageId, 'PermissionDenied');
            Assert.AreEqual(Before, Counts(), 'Denied repeat changes no business table.');
        end;
        Fixture.Cleanup(PrefixTok);
    end;

    [Test]
    procedure I80_EqualLinesAndPartialRepeat()
    var
        Rows: JsonArray;
        MixedRows: JsonArray;
        Payload: JsonObject;
        FirstEntryNo: Integer;
    begin
        Fixture.Seed(PrefixTok, false);
        Rows.Add(StopLine(false));
        Rows.Add(StopLine(false));
        Payload.Add('lines', Rows);
        Payload.Add('expectedCount', 2);
        Success(Invoke(Payload, 1033));
        Assert.AreEqual(2, OrderEntryCount(), 'expectedCount confirms two equal lines.');
        CheckRepeat(Payload, 0, LastOrderEntryNo());
        FirstEntryNo := LastOrderEntryNo();
        Success(Invoke(Request(LinkedLine(false)), 1033));
        // Line 0 is new. Lines 1 and 2 are posted; line 1 is named and line 2 has the highest entry number.
        MixedRows.Add(ScrapLine());
        MixedRows.Add(StopLine(false));
        MixedRows.Add(LinkedLine(false));
        Payload.Replace('lines', MixedRows);
        Payload.Replace('expectedCount', 3);
        CheckRepeat(Payload, 1, LastOrderEntryNo());
        Payload.Add('repeatAfterEntryNo', FirstEntryNo);
        CheckRepeat(Payload, 2, LastOrderEntryNo());
        Payload.Replace('repeatAfterEntryNo', LastOrderEntryNo());
        Success(Invoke(Payload, 1039));
        Assert.AreEqual(6, OrderEntryCount(), 'All three lines are posted after the explicit repeat.');
        Fixture.Cleanup(PrefixTok);
    end;

    [Test]
    procedure I80_RolledBackAttemptDoesNotBlockRetry()
    var
        Fault: Codeunit "Mfg Capacity Post Fault ori";
        Rows: JsonArray;
        Payload: JsonObject;
    begin
        Fixture.Seed(PrefixTok, false);
        Rows.Add(StopLine(false));
        Rows.Add(StopLine(false));
        Payload.Add('lines', Rows);
        Payload.Add('expectedCount', 2);
        BindSubscription(Fault);
        RefuseWithText(Payload, 'BusinessCentralError', 'Injected capacity posting-stage rollback failure');
        UnbindSubscription(Fault);
        Success(Invoke(Payload, 1039));
        Assert.AreEqual(2, OrderEntryCount(), 'The retry after a rollback posts both lines.');
        Fixture.Cleanup(PrefixTok);
    end;

    [Test]
    [HandlerFunctions('ConfirmReversal,ReversalPosted')]
    procedure I80_ReversedEntryIsNotARepeat()
    var
        Routing: Record "Prod. Order Routing Line";
        Entry: Record "Capacity Ledger Entry";
        Reverse: JsonObject;
        EntryNos: JsonArray;
        Line: JsonObject;
    begin
        Fixture.Seed(PrefixTok, false);
        // Only an operation that is not the last one can be reversed by its capacity entry.
        Routing.Get(Routing.Status::Released, PrefixTok, 10000, PrefixTok, '10');
        Routing."Next Operation No." := '20';
        Routing.Modify();
        Line := LinkedLine(false);
        Success(Invoke(Request(Line), 1033));
        EntryNos.Add(LastOrderEntryNo());
        Reverse.Add('prodOrderNo', PrefixTok);
        Reverse.Add('capacityLedgerEntryNos', EntryNos);
        Reverse.Add('expectedCount', 1);
        Commit();
        Success(Data.Invoke("Message Type ori"::"Manufacturing.Output.Reverse", Reverse, 1033, false));
        Success(Invoke(Request(Line), 1039));
        Entry.SetRange("Order No.", PrefixTok);
        Entry.SetRange(Reversed, false);
        Assert.AreEqual(1, Entry.Count(), 'The corrected posting is accepted once.');
        CheckRepeat(Request(Line), 0, LastOrderEntryNo());
        Fixture.Cleanup(PrefixTok);
    end;

    [Test]
    procedure I80_HelpDocumentsRepeatContract()
    var
        Contract: Interface "Msg Contract ori";
        Kind: Enum "Message Type ori";
        Parameters: JsonArray;
        Errors: JsonArray;
        Effect: JsonObject;
        Workflow: JsonObject;
        Notes: Text;
        Part: Text;
    begin
        Kind := Kind::"Manufacturing.CapacityJournal.Post";
        Contract := Kind;
        Contract.GetParameters(Parameters);
        Contract.GetErrors(Errors);
        Contract.GetEffect(Effect);
        Contract.GetWorkflow(Workflow);
        Contract.GetNotes(Notes);
        Parameters.WriteTo(Part);
        Assert.IsTrue(Part.Contains('"repeatAfterEntryNo"'), 'Parameter documented.');
        Errors.WriteTo(Part);
        Assert.IsTrue(Part.Contains('repeatAfterEntryNo'), 'Repeat refusal documented.');
        Workflow.WriteTo(Part);
        Assert.IsTrue(Part.Contains('repeatAfterEntryNo'), 'Retry workflow documented.');
        Assert.IsTrue(Notes.Contains('repeatAfterEntryNo'), 'Known limit documented.');
        Effect.WriteTo(Part);
        Assert.IsTrue(Part.Contains('repeatAfterEntryNo'), 'Effect documents the repeat rule.');
        Assert.IsFalse(Part.Contains('posts again'), 'The old retry statement is gone.');
    end;

    local procedure CheckRepeat(Payload: JsonObject; LineIndex: Integer; EntryNo: Integer)
    begin
        CheckRepeatInLanguage(Payload, LineIndex, EntryNo, 1033, 'already posted');
        CheckRepeatInLanguage(Payload, LineIndex, EntryNo, 1039, 'þegar bókaður');
    end;

    local procedure CheckRepeatInLanguage(Payload: JsonObject; LineIndex: Integer; EntryNo: Integer; LanguageId: Integer; Expected: Text)
    var
        Response: JsonObject;
        MessageId: Guid;
        Before: Text;
        Reason: Text;
        NextStep: Text;
    begin
        Before := Counts();
        Commit();
        Response := Data.Invoke("Message Type ori"::"Manufacturing.CapacityJournal.Post", Payload, LanguageId, false, MessageId);
        Data.AssertRefusal(Response, 'PreconditionFailed');
        LogFixture.AssertLoggedError(MessageId, 'PreconditionFailed');
        Assert.AreEqual('lines[' + Format(LineIndex, 0, 9) + ']', Data.TextValue(Response, 'parameter'), 'First matching line.');
        Reason := Data.TextValue(Response, 'error');
        Assert.IsTrue(Reason.Contains(Expected), 'Localized reason: ' + Reason);
        Assert.IsTrue(Reason.Contains(' ' + Format(EntryNo, 0, 9) + '.'), 'Highest matching entry number: ' + Reason);
        NextStep := Data.TextValue(Response, 'nextStep');
        Assert.IsTrue(NextStep.Contains('Data.Records.Get'), 'Next step reads the entry: ' + NextStep);
        Assert.IsTrue(NextStep.Contains('repeatAfterEntryNo ' + Format(EntryNo, 0, 9)), 'Next step names the repeat value: ' + NextStep);
        Assert.AreEqual(Before, Counts(), 'A repeat leaves no ledger entry, journal template, batch or line.');
    end;

    local procedure RefuseRepeatAfter(Payload: JsonObject)
    begin
        Refuse(Payload, 'InvalidParameterFormat');
        Assert.AreEqual('repeatAfterEntryNo', Data.TextValue(Invoke(Payload, 1039), 'parameter'), 'The parameter is named.');
    end;

    local procedure LastOrderEntryNo(): Integer
    var
        Entry: Record "Capacity Ledger Entry";
    begin
        Entry.SetRange("Order No.", PrefixTok);
        if Entry.FindLast() then
            exit(Entry."Entry No.");
    end;

    local procedure OrderEntryCount(): Integer
    var
        Entry: Record "Capacity Ledger Entry";
    begin
        Entry.SetRange("Order No.", PrefixTok);
        exit(Entry.Count());
    end;

    local procedure ScrapLine() Line: JsonObject
    begin
        Line := LinkedLine(false);
        Line.Remove('setupTime');
        Line.Remove('runTime');
        Line.Add('scrapQuantity', 0.1);
    end;

    local procedure StopLine(IsMachine: Boolean) Line: JsonObject
    begin
        if IsMachine then begin
            Line.Add('type', 'machineCenter');
            Line.Add('no', PrefixTok + '-M');
        end else begin
            Line.Add('type', 'workCenter');
            Line.Add('no', PrefixTok);
        end;
        Line.Add('postingDate', Format(WorkDate(), 0, 9));
        Line.Add('documentNo', PrefixTok);
        Line.Add('stopTime', 0.5);
        Line.Add('prodOrderNo', PrefixTok);
        Line.Add('operationNo', '10');
        Line.Add('stopCode', PrefixTok);
    end;

    local procedure UnlinkedLine(IsMachine: Boolean) Line: JsonObject
    begin
        Line := StopLine(IsMachine);
        Line.Remove('prodOrderNo');
        Line.Remove('operationNo');
        Line.Remove('stopCode');
    end;

    local procedure LinkedLine(IsMachine: Boolean) Line: JsonObject
    begin
        Line := StopLine(IsMachine);
        Line.Remove('stopTime');
        Line.Remove('stopCode');
        Line.Add('setupTime', 0.25);
        Line.Add('runTime', 0.5);
    end;

    local procedure Request(Line: JsonObject) Payload: JsonObject
    var
        Rows: JsonArray;
    begin
        Rows.Add(Line);
        Payload.Add('lines', Rows);
        Payload.Add('expectedCount', 1);
    end;

    local procedure Invoke(Payload: JsonObject; LanguageId: Integer): JsonObject
    begin
        Commit();
        exit(Data.Invoke("Message Type ori"::"Manufacturing.CapacityJournal.Post", Payload, LanguageId, false));
    end;

    local procedure Refuse(Payload: JsonObject; Code: Text)
    begin
        RefuseWithText(Payload, Code, '');
    end;

    local procedure RefuseWithText(Payload: JsonObject; Code: Text; RequiredText: Text)
    var
        Response: JsonObject;
        MessageId: Guid;
        Languages: List of [Integer];
        LanguageId: Integer;
        Before: Text;
        Raw: Text;
    begin
        Before := Counts();
        Languages.Add(1033);
        Languages.Add(1039);
        foreach LanguageId in Languages do begin
            Commit();
            Response := Data.Invoke("Message Type ori"::"Manufacturing.CapacityJournal.Post", Payload, LanguageId, false, MessageId);
            Response.WriteTo(Raw);
            Assert.AreEqual(Code, Data.TextValue(Response, 'code'), 'Refusal: ' + Raw);
            Data.AssertRefusal(Response, Code);
            if RequiredText <> '' then
                Assert.IsTrue(Raw.Contains(RequiredText), 'Expected native posting-stage failure: ' + Raw);
            LogFixture.AssertLoggedError(MessageId, Code);
            Assert.AreEqual(Before, Counts(), 'All C1 ledger and journal tables unchanged.');
        end;
    end;

    local procedure Counts(): Text
    var
        Capacity: Record "Capacity Ledger Entry";
        ItemEntry: Record "Item Ledger Entry";
        ValueEntry: Record "Value Entry";
        Register: Record "Item Register";
        Journal: Record "Item Journal Line";
        Batch: Record "Item Journal Batch";
        JournalTemplate: Record "Item Journal Template";
    begin
        exit(StrSubstNo('%1/%2/%3/%4/%5/%6/%7', Capacity.Count(), ItemEntry.Count(), ValueEntry.Count(), Register.Count(), Journal.Count(), Batch.Count(), JournalTemplate.Count()));
    end;

    local procedure Success(Response: JsonObject)
    var
        Raw: Text;
    begin
        Response.WriteTo(Raw);
        Assert.AreEqual('Success', Data.TextValue(Response, 'status'), Raw);
    end;

    [ConfirmHandler]
    procedure ConfirmReversal(Question: Text[1024]; var Reply: Boolean)
    begin
        // Native reversal asks for confirmation in a client session.
        Reply := true;
    end;

    [MessageHandler]
    procedure ReversalPosted(MessageText: Text[1024])
    begin
    end;
}
