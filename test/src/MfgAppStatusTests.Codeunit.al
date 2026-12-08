namespace Origo.Bifrost.Manufacturing.Test;

using Microsoft.Manufacturing.Setup;
using Origo.Bifrost;
using System.TestLibraries.Utilities;
using System.Utilities;

/// <summary>
/// mfg#50: Bifrost Manufacturing answers Foundation's Help.Apps.Get status event for its own app id only.
/// Every call goes through the public dispatcher in 1033 or 1039; Manufacturing Setup changes roll back with the test.
/// </summary>
codeunit 97684 "Mfg App Status Tests ori"
{
    Subtype = Test;
    TestPermissions = Disabled;

    var
        Assert: Codeunit "Library Assert";
        AppNameTok: Label 'Bifrost Manufacturing', Locked = true;
        FoundationNameTok: Label 'Bifrost Foundation', Locked = true;
        ReadTypeTok: Label 'Manufacturing.ComponentAvailability.Get', Locked = true;
        SetupTextEnTok: Label 'Open Manufacturing Setup and fill in the manufacturing defaults.', Locked = true;
        OrderNosTextEnTok: Label 'In Manufacturing Setup, choose a number series for planned, firm planned and released production orders.', Locked = true;
        OrderNosTextIsTok: Label 'Veldu í framleiðslugrunni númeraröð fyrir áætlaðar, fastáætlaðar og útgefnar framleiðslupantanir.', Locked = true;
        CapacityTextEnTok: Label 'In Manufacturing Setup, choose the unit of measure in Show Capacity In.', Locked = true;
        ReadyTextEnTok: Label 'Setup is complete. Check component availability for a production order with Manufacturing.ComponentAvailability.Get.', Locked = true;
        ReadyTextIsTok: Label 'Uppsetningu er lokið. Athugaðu framboð íhluta fyrir framleiðslupöntun með Manufacturing.ComponentAvailability.Get.', Locked = true;
        NoOwnSetupIsTok: Label 'Bifröst - framleiðsla hefur enga eigin uppsetningarsíðu. Hún notar framleiðslugrunn Business Central.', Locked = true;

    [Test]
    procedure Overview_MissingOrderNos_NotReady_1033()
    var
        Entry: JsonObject;
    begin
        // [GIVEN] Manufacturing Setup without a released order number series
        PrepareSetup(true, false, true);

        // [WHEN] Help.Apps.Get lists the apps in English
        Entry := FindEntry(Invoke('', 1033), 'setupNotFinished', AppNameTok);

        // [THEN] the app answered itself, is not ready and names the number series step
        Assert.AreEqual('app', TextOf(Entry, 'statusSource'), 'Bifrost Manufacturing answers its own status.');
        Assert.AreEqual(OrderNosTextEnTok, TextOf(Entry, 'nextStep'), 'The next step names the number series.');
        Assert.IsFalse(Entry.Contains('nextMessageType'), 'Setup is done on a page, not by a message type.');
        // Overview readiness is expressed by bucket membership; detail requires the ready field.
        Entry := ResultOf(Invoke(AppNameTok, 1033));
        Assert.IsFalse(BoolOf(Entry, 'ready'), 'The detail is not ready without the number series.');
    end;

    [Test]
    procedure Overview_NoSetupRecord_NextStepOpensSetup_1033()
    var
        Entry: JsonObject;
    begin
        // [GIVEN] no Manufacturing Setup record at all
        DeleteSetup();

        // [WHEN] Help.Apps.Get lists the apps
        Entry := FindEntry(Invoke('', 1033), 'setupNotFinished', AppNameTok);

        // [THEN] the first step, Manufacturing Setup itself, is the next action
        Assert.AreEqual('app', TextOf(Entry, 'statusSource'), 'Bifrost Manufacturing answers its own status.');
        Assert.AreEqual(SetupTextEnTok, TextOf(Entry, 'nextStep'), 'The next step opens Manufacturing Setup.');
    end;

    [Test]
    procedure Overview_MissingCapacityUnit_NotReady_1033()
    var
        Entry: JsonObject;
    begin
        // [GIVEN] number series but no capacity unit of measure
        PrepareSetup(true, true, false);

        // [WHEN] Help.Apps.Get lists the apps
        Entry := FindEntry(Invoke('', 1033), 'setupNotFinished', AppNameTok);

        // [THEN] the capacity step is next
        Assert.AreEqual(CapacityTextEnTok, TextOf(Entry, 'nextStep'), 'The next step names Show Capacity In.');
    end;

    [Test]
    procedure Detail_MissingOrderNos_StepsAndNotes_1039()
    var
        Entry: JsonObject;
        Steps: JsonArray;
    begin
        // [GIVEN] Manufacturing Setup without a planned order number series
        PrepareSetup(false, true, true);

        // [WHEN] Help.Apps.Get returns the app detail in Icelandic
        Entry := ResultOf(Invoke(AppNameTok, 1039));

        // [THEN] three steps in order, the number series step open, Icelandic next step and notes
        Assert.AreEqual('app', TextOf(Entry, 'statusSource'), 'The detail names the app as source.');
        Assert.IsFalse(BoolOf(Entry, 'ready'), 'The detail is not ready.');
        Steps := ArrayOf(Entry, 'setupSteps');
        Assert.AreEqual(3, Steps.Count(), 'Three setup steps.');
        AssertStep(Steps, 0, 'MFGSETUP', true);
        AssertStep(Steps, 1, 'ORDERNOS', false);
        AssertStep(Steps, 2, 'CAPACITY', true);
        Assert.AreEqual(OrderNosTextIsTok, TextOf(Entry, 'nextStep'), 'Icelandic next step.');
        Assert.AreEqual(2, ArrayOf(Entry, 'notes').Count(), 'Two notes in the detail.');
        Assert.AreEqual(NoOwnSetupIsTok, ValueAt(ArrayOf(Entry, 'notes'), 0), 'Icelandic note that the app has no setup page of its own.');
    end;

    [Test]
    procedure Overview_FullySetUp_Ready_1033()
    var
        Entry: JsonObject;
    begin
        // [GIVEN] Manufacturing Setup with every number series and a capacity unit
        PrepareSetup(true, true, true);

        // [WHEN] Help.Apps.Get lists the apps
        Entry := FindEntry(Invoke('', 1033), 'ready', AppNameTok);

        // [THEN] the app is ready and points a caller at a read message type
        Assert.AreEqual('app', TextOf(Entry, 'statusSource'), 'Bifrost Manufacturing answers its own status.');
        Assert.AreEqual(ReadyTextEnTok, TextOf(Entry, 'nextStep'), 'A ready app suggests a read.');
        Assert.AreEqual(ReadTypeTok, TextOf(Entry, 'nextMessageType'), 'The suggested read is a registered message type.');
        // Catalogue-backed overview entries omit ready; detail always includes it.
        Entry := ResultOf(Invoke(AppNameTok, 1033));
        Assert.IsTrue(BoolOf(Entry, 'ready'), 'The detail is ready when the setup is complete.');
    end;

    [Test]
    procedure Detail_FullySetUp_AllStepsCompleted_1039()
    var
        Entry: JsonObject;
        Steps: JsonArray;
    begin
        // [GIVEN] Manufacturing Setup complete
        PrepareSetup(true, true, true);

        // [WHEN] Help.Apps.Get returns the detail in Icelandic
        Entry := ResultOf(Invoke(AppNameTok, 1039));

        // [THEN] ready, every step completed, the read next step in Icelandic
        Assert.IsTrue(BoolOf(Entry, 'ready'), 'The detail is ready.');
        Steps := ArrayOf(Entry, 'setupSteps');
        Assert.AreEqual(3, Steps.Count(), 'Three setup steps.');
        AssertStep(Steps, 0, 'MFGSETUP', true);
        AssertStep(Steps, 1, 'ORDERNOS', true);
        AssertStep(Steps, 2, 'CAPACITY', true);
        Assert.AreEqual(ReadyTextIsTok, TextOf(Entry, 'nextStep'), 'Icelandic ready next step.');
    end;

    [Test]
    procedure OtherApp_FoundationEntry_NotAnsweredByManufacturing()
    var
        Entry: JsonObject;
    begin
        // [GIVEN] Manufacturing Setup complete, so Bifrost Manufacturing answers ready for itself
        PrepareSetup(true, true, true);

        // [WHEN] Help.Apps.Get returns the Foundation detail
        Entry := ResultOf(Invoke(FoundationNameTok, 1033));

        // [THEN] Foundation's entry carries none of the Manufacturing answer
        Assert.AreNotEqual(ReadyTextEnTok, TextOf(Entry, 'nextStep'), 'The Manufacturing next step must not reach another app.');
        if Entry.Contains('setupSteps') then
            Assert.IsFalse(Format(ArrayOf(Entry, 'setupSteps')).Contains('ORDERNOS'), 'The Manufacturing steps must not reach another app.');
    end;

    local procedure PrepareSetup(PlannedNos: Boolean; ReleasedNos: Boolean; Capacity: Boolean)
    var
        Setup: Record "Manufacturing Setup";
    begin
        if not Setup.Get() then begin
            Setup.Init();
            Setup.Insert(false);
        end;
        Setup."Planned Order Nos." := CodeOrBlank(PlannedNos, 'XMFG50P');
        Setup."Firm Planned Order Nos." := CodeOrBlank(true, 'XMFG50F');
        Setup."Released Order Nos." := CodeOrBlank(ReleasedNos, 'XMFG50R');
        Setup."Show Capacity In" := CodeOrBlank(Capacity, 'XMFG50');
        Setup.Modify(false);
    end;

    local procedure DeleteSetup()
    var
        Setup: Record "Manufacturing Setup";
    begin
        if Setup.Get() then
            Setup.Delete(false);
    end;

    local procedure CodeOrBlank(Filled: Boolean; Value: Code[10]): Code[10]
    begin
        if Filled then
            exit(Value);
        exit('');
    end;

    local procedure Invoke(Subject: Text[250]; LanguageId: Integer): JsonObject
    var
        Dispatcher: Codeunit "Dispatcher ori";
        ResponseBlob: Codeunit "Temp Blob";
        Input: BigText;
        ResponseStream: InStream;
        ResponseText: Text;
        ContentType: Text[100];
        MessageId: Guid;
        TaskId: Guid;
        ResponseTime: Duration;
        Response: JsonObject;
    begin
        Input.AddText('{}');
        Dispatcher.EnqueueAndProcess("Message Type ori"::"Help.Apps.Get", "Message Version ori"::"1.0", Subject, '', 'text/json', Input, TaskId, LanguageId, MessageId, ResponseBlob, ContentType, ResponseTime, true);
        ResponseBlob.CreateInStream(ResponseStream, TextEncoding::UTF8);
        ResponseStream.ReadText(ResponseText);
        Assert.IsTrue(Response.ReadFrom(ResponseText), 'Dispatcher must return JSON.');
        exit(Response);
    end;

    local procedure ResultOf(Response: JsonObject): JsonObject
    var
        Token: JsonToken;
    begin
        Assert.IsTrue(Response.Get('result', Token), 'Help.Apps.Get must return a result: ' + Format(Response));
        exit(Token.AsObject());
    end;

    local procedure FindEntry(Response: JsonObject; Bucket: Text; Name: Text): JsonObject
    var
        Token: JsonToken;
        Entry: JsonToken;
    begin
        ResultOf(Response).Get(Bucket, Token);
        foreach Entry in Token.AsArray() do
            if TextOf(Entry.AsObject(), 'name') = Name then
                exit(Entry.AsObject());
        Error('%1 is not in %2: %3', Name, Bucket, Format(Response));
    end;

    local procedure AssertStep(Steps: JsonArray; Index: Integer; Code: Text; Completed: Boolean)
    var
        Token: JsonToken;
    begin
        Steps.Get(Index, Token);
        Assert.AreEqual(Code, TextOf(Token.AsObject(), 'code'), 'Step order.');
        Assert.AreEqual(Completed, BoolOf(Token.AsObject(), 'completed'), 'Step ' + Code + ' completed flag.');
    end;

    local procedure ArrayOf(Object: JsonObject; Name: Text): JsonArray
    var
        Token: JsonToken;
    begin
        Assert.IsTrue(Object.Get(Name, Token), 'Missing ' + Name);
        exit(Token.AsArray());
    end;

    local procedure ValueAt(Values: JsonArray; Index: Integer): Text
    var
        Token: JsonToken;
    begin
        Values.Get(Index, Token);
        exit(Token.AsValue().AsText());
    end;

    local procedure TextOf(Object: JsonObject; Name: Text): Text
    var
        Token: JsonToken;
    begin
        if Object.Get(Name, Token) then
            exit(Token.AsValue().AsText());
        exit('');
    end;

    local procedure BoolOf(Object: JsonObject; Name: Text): Boolean
    var
        Token: JsonToken;
    begin
        Assert.IsTrue(Object.Get(Name, Token), 'Missing ' + Name);
        exit(Token.AsValue().AsBoolean());
    end;
}
