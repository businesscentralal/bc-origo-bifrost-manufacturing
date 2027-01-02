namespace Origo.Bifrost.Manufacturing.Test;

using Origo.Bifrost;
using System.TestLibraries.Utilities;

/// <summary>Story #6 AC16: contract chapters and effects of the three types.</summary>
codeunit 97626 "Mfg Status Contract Tests ori"
{
    Subtype = Test;
    TestPermissions = Disabled;

    var
        Assert: Codeunit "Library Assert";
        Data: Codeunit "Mfg Test Data ori";

    [Test]
    procedure Scenario_AC16_Effects_AndErrors()
    begin
        AssertContract("Message Type ori"::"Manufacturing.ProductionOrder.ChangeStatus", 'write', false);
        AssertContract("Message Type ori"::"Manufacturing.ProductionOrder.Finish", 'irreversible', true);
        AssertContract("Message Type ori"::"Manufacturing.ProductionOrder.CheckFinish", 'read', false);
        AssertContract("Message Type ori"::"Manufacturing.ProductionOrder.Reopen", 'write', false);
    end;

    [Test]
    procedure Scenario_Issue111_UpdateUnitCost_DescribesTheOrderLines()
    var
        Contract: Interface "Msg Contract ori";
        Parameters: JsonArray;
        Token: JsonToken;
        Value: JsonToken;
        Description: Text;
    begin
        Contract := "Message Type ori"::"Manufacturing.ProductionOrder.Finish";
        Assert.IsTrue(Contract.GetParameters(Parameters), 'Finish declares parameters.');
        foreach Token in Parameters do begin
            Token.AsObject().Get('name', Value);
            if Value.AsValue().AsText() = 'updateUnitCost' then begin
                Token.AsObject().Get('description', Value);
                Description := Value.AsValue().AsText();
            end;
        end;
        Assert.IsTrue(Description.Contains('unit cost on the lines of the production order'), 'updateUnitCost recalculates the order lines: ' + Description);
        Assert.IsTrue(Description.Contains('cost adjustment'), 'The item card changes only through cost adjustment: ' + Description);
        Assert.IsFalse(Description.Contains('unit cost of the produced item'), 'The old, wrong statement is gone: ' + Description);
    end;

    [Test]
    procedure Scenario_AC15_CatalogueTexts_MatchSessionLanguage()
    var
        Discovery: Interface "Msg Interface ori";
        ChangeStatusDescription: Text;
        FinishDescription: Text;
        CheckFinishDescription: Text;
    begin
        ChangeStatusDescription := 'Changes the status of a production order to Firm Planned or Released with the standard Business Central status change. Commits.';
        FinishDescription := 'Finishes a released production order: posts backward-flushed consumption, adjusts work in process and moves the order to Finished. Commits and cannot be undone.';
        CheckFinishDescription := 'Shows what would block or warn when a released production order is finished. Changes nothing.';
        if GlobalLanguage() = 1039 then begin
            ChangeStatusDescription := 'Breytir stöðu framleiðslupöntunar í fastáætlaða eða útgefna með venjulegri stöðubreytingu Business Central. Framkvæmir Commit.';
            FinishDescription := 'Lýkur útgefinni framleiðslupöntun: bókar afturvirka notkun, jafnar vinnu í vinnslu og færir pöntunina í stöðuna lokið. Framkvæmir Commit og ekki er hægt að afturkalla.';
            CheckFinishDescription := 'Sýnir hvað myndi hindra eða vara við þegar útgefinni framleiðslupöntun er lokið. Breytir engu.';
        end;
        Discovery := "Message Type ori"::"Manufacturing.ProductionOrder.ChangeStatus";
        Assert.AreEqual(ChangeStatusDescription, Discovery.GetDescription(), 'ChangeStatus catalogue text.');
        Discovery := "Message Type ori"::"Manufacturing.ProductionOrder.Finish";
        Assert.AreEqual(FinishDescription, Discovery.GetDescription(), 'Finish catalogue text.');
        Discovery := "Message Type ori"::"Manufacturing.ProductionOrder.CheckFinish";
        Assert.AreEqual(CheckFinishDescription, Discovery.GetDescription(), 'CheckFinish catalogue text.');
    end;

    [Test]
    procedure Issue37_AC01_OnlyPostingTypesAreIrreversible()
    var
        MessageType: Enum "Message Type ori";
        Contract: Interface "Msg Contract ori";
        Effect: JsonObject;
        EffectToken: JsonToken;
        Ordinal: Integer;
        PostingCount: Integer;
        TypeCount: Integer;
        Posting: Boolean;
    begin
        // Story #37 + #6: enumerate every type registered in this app's ID range.
        // Gunnar 24.11.2026 (#42): ChangeStatus and CreateFromDemand are writes; only posting types are irreversible.
        foreach Ordinal in MessageType.Ordinals() do
            if (Ordinal >= 10077035) and (Ordinal <= 10077134) then begin
                MessageType := Enum::"Message Type ori".FromInteger(Ordinal);
                Contract := MessageType;
                Clear(Effect);
                Assert.IsTrue(Contract.GetEffect(Effect), 'Every manufacturing type declares its effect.');
                Assert.IsTrue(Effect.Get('effect', EffectToken), 'Effect classification is required.');
                Posting := MessageType in [MessageType::"Manufacturing.ProductionJournal.Post",
                    MessageType::"Manufacturing.CapacityJournal.Post",
                    MessageType::"Manufacturing.Output.Reverse", MessageType::"Manufacturing.Consumption.Reverse",
                    MessageType::"Manufacturing.ProductionOrder.Finish"];
                Assert.AreEqual(Posting, EffectToken.AsValue().AsText() = 'irreversible',
                    MessageType.Names().Get(MessageType.Ordinals().IndexOf(Ordinal)));
                if Posting then
                    PostingCount += 1;
                TypeCount += 1;
            end;
        Assert.AreEqual(5, PostingCount, 'All five posting types were checked.');
        Assert.IsTrue(TypeCount > PostingCount, 'Non-posting types were also checked.');
    end;

    [Test]
    procedure Issue37_AC03_ReopenSelectionIsBilingualWrite()
    var
        Discovery: Interface "Msg Discovery ori";
        PreviousLanguage: Integer;
        English: Text;
        Icelandic: Text;
    begin
        // Story #37 + #22: localized catalogue help must describe a write.
        Discovery := "Message Type ori"::"Manufacturing.ProductionOrder.Reopen";
        PreviousLanguage := GlobalLanguage();
        GlobalLanguage(1033);
        English := Discovery.GetSelectionDescription();
        GlobalLanguage(1039);
        Icelandic := Discovery.GetSelectionDescription();
        GlobalLanguage(PreviousLanguage);
        Assert.AreEqual('Reopen a finished production order once. Writes.', English, 'English write help.');
        Assert.AreEqual('Opnaðu lokna framleiðslupöntun aftur einu sinni. Skrifar.', Icelandic, 'Icelandic write help.');
    end;

    [Test]
    procedure Issue108_AC1_EveryNamedPermissionSetIsAssignable()
    var
        MessageType: Enum "Message Type ori";
        SetNames: List of [Text];
        SetName: Text;
        TypeName: Text;
        TypeCount: Integer;
    begin
        // Story #108 AC1: every manufacturing type, every help chapter and catalogue text.
        Assert.IsTrue(Data.IsAssignableSet('BIFROST Full ori'), 'Control: a permission set is assignable.');
        Assert.IsFalse(Data.IsAssignableSet('BIFROST MfgFull ori'), 'Control: a permission set extension is not assignable.');
        // By name, not by ID: Manufacturing.ProductionOrder.Print is registered outside the ID range of the others.
        foreach TypeName in MessageType.Names() do
            if TypeName.StartsWith('Manufacturing.') then begin
                MessageType := Enum::"Message Type ori".FromInteger(MessageType.Ordinals().Get(MessageType.Names().IndexOf(TypeName)));
                Assert.AreNotEqual(0, Data.NamedPermissionSets(PermissionSetText(MessageType)).Count(), 'The effect names a set: ' + Format(MessageType));
                SetNames := Data.NamedPermissionSets(AllHelpText(MessageType));
                foreach SetName in SetNames do
                    Assert.IsTrue(Data.IsAssignableSet(SetName), Format(MessageType) + ' names a set that cannot be assigned: ' + SetName);
                TypeCount += 1;
            end;
        Assert.AreEqual(27, TypeCount, 'Every manufacturing type was read. Update the count when a type is added.');
    end;

    [Test]
    procedure Issue108_AC1_CorrectedTypesNameEverySetThatOpensThem()
    var
        ReadSetsTok: Label 'BIFROST Read ori, BIFROST Full ori or BIFROST Mfg ori', Locked = true;
        WriteSetsTok: Label 'BIFROST Mfg ori or BIFROST Full ori', Locked = true;
    begin
        // Story #108 AC1 and clarification 1.
        Assert.AreEqual(WriteSetsTok, PermissionSetText("Message Type ori"::"Manufacturing.CapacityCalendar.Calculate"), 'Calendar calculation');
        Assert.AreEqual(ReadSetsTok, PermissionSetText("Message Type ori"::"Manufacturing.ProductionJournal.Get"), 'Production journal get');
        Assert.AreEqual(ReadSetsTok, PermissionSetText("Message Type ori"::"Manufacturing.ProductionJournal.PreviewPost"), 'Production journal preview');
        Assert.AreEqual(ReadSetsTok, PermissionSetText("Message Type ori"::"Manufacturing.ProductionOrder.Print"), 'Print');
        Assert.AreEqual(ReadSetsTok, PermissionSetText("Message Type ori"::"Manufacturing.ProductionOrder.CheckFinish"), 'Finish check');
    end;

    local procedure PermissionSetText(MessageType: Enum "Message Type ori"): Text
    var
        Contract: Interface "Msg Contract ori";
        Effect: JsonObject;
    begin
        Contract := MessageType;
        Contract.GetEffect(Effect);
        exit(Data.TextValue(Effect, 'permissionSet'));
    end;

    local procedure AllHelpText(MessageType: Enum "Message Type ori"): Text
    var
        Contract: Interface "Msg Contract ori";
        Discovery: Interface "Msg Interface ori";
        Content: TextBuilder;
        Envelope: JsonObject;
        Response: JsonObject;
        Effect: JsonObject;
        Workflow: JsonObject;
        Target: JsonArray;
        Parameters: JsonArray;
        Errors: JsonArray;
        Related: JsonArray;
        Examples: JsonArray;
        Overview: Text;
        Notes: Text;
    begin
        Contract := MessageType;
        Discovery := MessageType;
        if Contract.GetEnvelope(Envelope) then
            Content.AppendLine(Format(Envelope));
        if Contract.GetTarget(Target) then
            Content.AppendLine(Format(Target));
        if Contract.GetParameters(Parameters) then
            Content.AppendLine(Format(Parameters));
        if Contract.GetResponse(Response) then
            Content.AppendLine(Format(Response));
        if Contract.GetErrors(Errors) then
            Content.AppendLine(Format(Errors));
        if Contract.GetEffect(Effect) then
            Content.AppendLine(Format(Effect));
        if Contract.GetRelated(Related) then
            Content.AppendLine(Format(Related));
        if Contract.GetWorkflow(Workflow) then
            Content.AppendLine(Format(Workflow));
        if Contract.GetExamples(Examples) then
            Content.AppendLine(Format(Examples));
        if Contract.GetOverview(Overview) then
            Content.AppendLine(Overview);
        if Contract.GetNotes(Notes) then
            Content.AppendLine(Notes);
        Content.AppendLine(Discovery.GetDescription());
        exit(Content.ToText());
    end;

    local procedure AssertContract(MessageType: Enum "Message Type ori"; ExpectedEffect: Text; Writing: Boolean)
    var
        Contract: Interface "Msg Contract ori";
        Envelope: JsonObject;
        Effect: JsonObject;
        Response: JsonObject;
        Workflow: JsonObject;
        Target: JsonArray;
        Parameters: JsonArray;
        Errors: JsonArray;
        Related: JsonArray;
        Examples: JsonArray;
        Overview: Text;
        Notes: Text;
        ErrorsText: Text;
        EffectText: Text;
        Token: JsonToken;
    begin
        Contract := MessageType;
        Assert.IsTrue(Contract.GetEnvelope(Envelope), 'envelope');
        Assert.IsTrue(Contract.GetTarget(Target), 'target');
        Assert.IsTrue(Contract.GetParameters(Parameters), 'parameters');
        Assert.IsTrue(Contract.GetResponse(Response), 'response');
        Assert.IsTrue(Contract.GetErrors(Errors), 'errors');
        Assert.IsTrue(Contract.GetEffect(Effect), 'effect');
        Assert.IsTrue(Contract.GetRelated(Related), 'related');
        Assert.IsTrue(Contract.GetWorkflow(Workflow), 'workflow');
        Assert.IsTrue(Contract.GetExamples(Examples), 'examples');
        Assert.IsTrue(Contract.GetOverview(Overview), 'overview');
        Assert.IsTrue(Contract.GetNotes(Notes), 'notes');
        Effect.Get('effect', Token);
        Assert.AreEqual(ExpectedEffect, Token.AsValue().AsText(), 'effect');
        Errors.WriteTo(ErrorsText);
        Effect.WriteTo(EffectText);
        if MessageType = "Message Type ori"::"Manufacturing.ProductionOrder.CheckFinish" then begin
            Assert.IsTrue(ErrorsText.Contains('PermissionDenied'), 'CheckFinish documents its native read refusal.');
            Assert.IsTrue(ErrorsText.Contains('native read access'), 'CheckFinish names native read access.');
            Assert.IsFalse(ErrorsText.Contains('BIFROST MfgPost ori'), 'CheckFinish does not require the posting token.');
        end;
        if Writing then begin
            Assert.IsTrue(EffectText.Contains('commits'), 'The effect text says the call commits.');
            Assert.IsTrue(ErrorsText.Contains('ConfirmationRequired'), 'ConfirmationRequired');
            Assert.IsTrue(ErrorsText.Contains('ConfirmationMismatch'), 'ConfirmationMismatch');
            Assert.IsTrue(ErrorsText.Contains('PermissionDenied'), 'PermissionDenied');
        end;
        if MessageType = "Message Type ori"::"Manufacturing.ProductionOrder.Finish" then
            Assert.IsTrue(ErrorsText.Contains('PreconditionFailed'), 'PreconditionFailed');
    end;
}
