namespace Origo.Bifrost.Manufacturing.Test;

using Microsoft.Manufacturing.MachineCenter;
using Microsoft.Manufacturing.WorkCenter;
using Origo.Bifrost;
using System.TestLibraries.Security.AccessControl;
using System.TestLibraries.Utilities;

/// <summary>Issue 30 Load acceptance, boundary, refusal, language and restricted-role tests through the dispatcher.</summary>
codeunit 97658 "Mfg Capacity Tests ori"
{
    Subtype = Test;
    TestPermissions = Disabled;

    var
        Fixture: Codeunit "Mfg Capacity Test Lib ori";
        Data: Codeunit "Mfg Test Data ori";
        Assert: Codeunit "Library Assert";
        PrefixTok: Label 'X30CAPT', Locked = true;

    [Test]
    procedure AC03_WorkCenterMatchesNativeLoad()
    begin
        CheckNative(false);
    end;

    [Test]
    procedure AC03_MachineCenterMatchesNativeLoad()
    begin
        CheckNative(true);
    end;

    local procedure CheckNative(IsMachine: Boolean)
    var
        Center: Record "Work Center";
        Machine: Record "Machine Center";
        Request: JsonObject;
        Response: JsonObject;
        Row: JsonObject;
        Token: JsonToken;
        Rows: JsonArray;
        LanguageId: Integer;
        Languages: List of [Integer];
        Capacity: Decimal;
        Allocated: Decimal;
        TotalNeed: Decimal;
        StartDate: Date;
        EndDate: Date;
    begin
        Fixture.Seed(PrefixTok, IsMachine);
        Request := Fixture.Request(PrefixTok, IsMachine);
        Languages.Add(1033);
        Languages.Add(1039);
        foreach LanguageId in Languages do begin
            Response := Fixture.Invoke(Request, LanguageId);
            Success(Response);
            Assert.AreEqual(PrefixTok, Data.TextValue(Response, 'capacityUnitOfMeasure'), 'Fixture capacity unit.');
            Response.Get('periods', Token);
            Rows := Token.AsArray();
            TotalNeed := 0;
            Assert.AreEqual(2, Rows.Count(), 'Inclusive two-day range.');
            foreach Token in Rows do begin
                Row := Token.AsObject();
                Evaluate(StartDate, Data.TextValue(Row, 'startingDate'), 9);
                Evaluate(EndDate, Data.TextValue(Row, 'endingDate'), 9);
                if IsMachine then begin
                    Machine.Get(PrefixTok + '-M');
                    Machine.SetRange("Date Filter", StartDate, EndDate);
                    Machine.CalcFields("Capacity (Effective)", "Prod. Order Need (Qty.)");
                    Capacity := Machine."Capacity (Effective)";
                    Allocated := Machine."Prod. Order Need (Qty.)";
                end else begin
                    Center.Get(PrefixTok);
                    Center.SetRange("Date Filter", StartDate, EndDate);
                    Center.CalcFields("Capacity (Effective)", "Prod. Order Need (Qty.)");
                    Capacity := Center."Capacity (Effective)";
                    Allocated := Center."Prod. Order Need (Qty.)";
                end;
                Assert.AreEqual(Capacity, Data.NumberValue(Row, 'capacity'), 'Native capacity.');
                Assert.AreEqual(Allocated, Data.NumberValue(Row, 'allocatedQuantity'), 'Native production demand.');
                Assert.AreEqual(Capacity - Allocated, Data.NumberValue(Row, 'availability'), 'Native availability.');
                Assert.IsTrue(Capacity > 0, 'Calculated calendar capacity.');
                Assert.AreEqual(Round(Allocated / Capacity * 100, 0.01), Data.NumberValue(Row, 'loadPercent'), 'Clarified two-decimal percentage.');
                TotalNeed += Allocated;
            end;
            Assert.IsTrue(TotalNeed > 0, 'The released order contributes scheduled demand.');
        end;
        Fixture.Cleanup(PrefixTok);
    end;

    [Test]
    procedure AC03_PartialWeeksAndMonthsBothLanguages()
    var
        Request: JsonObject;
        Response: JsonObject;
        Token: JsonToken;
        Rows: JsonArray;
        LanguageId: Integer;
        Languages: List of [Integer];
    begin
        Fixture.Seed(PrefixTok, false);
        Languages.Add(1033);
        Languages.Add(1039);
        foreach LanguageId in Languages do begin
            Request := Fixture.Request(PrefixTok, false);
            Request.Replace('startingDate', '2026-12-30');
            Request.Replace('endingDate', '2027-01-05');
            Request.Replace('periodType', 'week');
            Response := Fixture.Invoke(Request, LanguageId);
            Success(Response);
            Response.Get('periods', Token);
            Rows := Token.AsArray();
            Assert.AreEqual(2, Rows.Count(), 'Clipped ISO weeks cross year.');
            AssertDates(Rows, 0, '2026-12-30', '2027-01-03');
            AssertDates(Rows, 1, '2027-01-04', '2027-01-05');
            Request.Replace('periodType', 'month');
            Response := Fixture.Invoke(Request, LanguageId);
            Success(Response);
            Response.Get('periods', Token);
            Rows := Token.AsArray();
            Assert.AreEqual(2, Rows.Count(), 'Clipped calendar months cross year.');
            AssertDates(Rows, 0, '2026-12-30', '2026-12-31');
            AssertDates(Rows, 1, '2027-01-01', '2027-01-05');
        end;
        Fixture.Cleanup(PrefixTok);
    end;

    [Test]
    procedure AC03_ZeroCapacityAndMaximumDate()
    var
        Request: JsonObject;
        Response: JsonObject;
        Token: JsonToken;
        Row: JsonObject;
        PeriodTypes: List of [Text];
        PeriodType: Text;
        LanguageId: Integer;
        Languages: List of [Integer];
    begin
        Fixture.Seed(PrefixTok, false);
        PeriodTypes := 'day|week|month'.Split('|');
        Languages.Add(1033);
        Languages.Add(1039);
        foreach LanguageId in Languages do
            foreach PeriodType in PeriodTypes do begin
                Request := Fixture.Request(PrefixTok, true);
                Request.Replace('startingDate', '9999-12-31');
                Request.Replace('endingDate', '9999-12-31');
                Request.Replace('periodType', PeriodType);
                Response := Fixture.Invoke(Request, LanguageId);
                Success(Response);
                Response.Get('periods', Token);
                Assert.AreEqual(1, Token.AsArray().Count(), 'One final period, with no date overflow.');
                Token.AsArray().Get(0, Token);
                Row := Token.AsObject();
                Assert.AreEqual(0, Data.NumberValue(Row, 'capacity'), 'No calendar in this range.');
                Assert.AreEqual(0, Data.NumberValue(Row, 'allocatedQuantity'), 'No demand in this range.');
                Row.Get('loadPercent', Token);
                Assert.IsTrue(Token.AsValue().IsNull(), 'Zero capacity is JSON null.');
            end;
        Fixture.Cleanup(PrefixTok);
    end;

    [Test]
    procedure C1_MissingEmptyInvalidAndUnknownParameters()
    var
        Request: JsonObject;
        Keys: List of [Text];
        KeyName: Text;
        NullValue: JsonValue;
    begin
        Fixture.Seed(PrefixTok, false);
        Keys := 'type|no|startingDate|endingDate|periodType'.Split('|');
        NullValue.SetValueToNull();
        foreach KeyName in Keys do begin
            Request := Fixture.Request(PrefixTok, false);
            Request.Remove(KeyName);
            Fixture.Refusal(Request, 'MissingParameter');
            Request := Fixture.Request(PrefixTok, false);
            Request.Replace(KeyName, '');
            Fixture.Refusal(Request, 'InvalidParameterFormat');
            Request.Replace(KeyName, true);
            Fixture.Refusal(Request, 'InvalidParameterFormat');
            Request.Replace(KeyName, NullValue);
            Fixture.Refusal(Request, 'InvalidParameterFormat');
        end;
        Request := Fixture.Request(PrefixTok, false);
        Request.Add('unexpected', 1);
        Fixture.Refusal(Request, 'UnknownParameter');
        Request := Fixture.Request(PrefixTok, false);
        Request.Replace('type', 'resource');
        Fixture.Refusal(Request, 'InvalidParameterFormat');
        Request.Replace('type', 'workcenter');
        Fixture.Refusal(Request, 'InvalidParameterFormat');
        Request := Fixture.Request(PrefixTok, false);
        Request.Replace('periodType', 'year');
        Fixture.Refusal(Request, 'InvalidParameterFormat');
        Request := Fixture.Request(PrefixTok, false);
        Request.Replace('startingDate', '2026-02-30');
        Fixture.Refusal(Request, 'InvalidParameterFormat');
        Request.Replace('startingDate', '2026-2-01');
        Fixture.Refusal(Request, 'InvalidParameterFormat');
        Request.Replace('startingDate', Format(WorkDate() + 2, 0, 9));
        Fixture.Refusal(Request, 'InvalidParameterFormat');
        Fixture.Cleanup(PrefixTok);
    end;

    [Test]
    procedure C1_IdentitiesBoundariesAndBlockedCenters()
    var
        Center: Record "Work Center";
        Other: Record "Work Center";
        Machine: Record "Machine Center";
        Request: JsonObject;
        LanguageId: Integer;
        Languages: List of [Integer];
    begin
        Fixture.Seed(PrefixTok, false);
        Center.Get(PrefixTok);
        Other := Center;
        Other."No." := CopyStr('X12345678901234567890', 1, MaxStrLen(Other."No."));
        Other.Insert(false);
        Request := Fixture.Request(PrefixTok, false);
        Request.Replace('no', Other."No.");
        Languages.Add(1033);
        Languages.Add(1039);
        foreach LanguageId in Languages do
            Success(Fixture.Invoke(Request, LanguageId));
        Request.Replace('no', 'X123456789012345678901');
        Fixture.Refusal(Request, 'InvalidParameterFormat');
        Request := Fixture.Request(PrefixTok, false);
        Request.Replace('no', 'X30-NOT-FOUND');
        Fixture.Refusal(Request, 'RecordNotFound');
        Request := Fixture.Request(PrefixTok, false);
        Request.Add('systemId', Format(Other.SystemId, 0, 4));
        Fixture.Refusal(Request, 'ConflictingIdentifiers');
        Request.Replace('systemId', Format(Center.SystemId, 0, 4));
        Fixture.Refusal(Request, 'InvalidParameterFormat');
        Request.Remove('no');
        foreach LanguageId in Languages do
            Success(Fixture.Invoke(Request, LanguageId));
        Request.Replace('systemId', 'not-a-guid');
        Fixture.Refusal(Request, 'InvalidParameterFormat');
        Request.Replace('systemId', '00000000-0000-0000-0000-000000000000');
        Fixture.Refusal(Request, 'InvalidParameterFormat');
        Request.Replace('systemId', Format(CreateGuid(), 0, 4));
        Fixture.Refusal(Request, 'RecordNotFound');
        Request := Fixture.Request(PrefixTok, false);
        Center.Blocked := true;
        Center.Modify();
        Fixture.Refusal(Request, 'PreconditionFailed');
        Request := Fixture.Request(PrefixTok, true);
        Fixture.Refusal(Request, 'PreconditionFailed');
        Center.Blocked := false;
        Center.Modify();
        Machine.Get(PrefixTok + '-M');
        Machine.Blocked := true;
        Machine.Modify();
        Fixture.Refusal(Request, 'PreconditionFailed');
        Machine.Blocked := false;
        Machine.Modify();
        Request.Add('systemId', Format(Machine.SystemId, 0, 4));
        Fixture.Refusal(Request, 'InvalidParameterFormat');
        Request.Remove('no');
        foreach LanguageId in Languages do
            Success(Fixture.Invoke(Request, LanguageId));
        Other.Delete();
        Request := Fixture.Request(PrefixTok, true);
        Request.Replace('no', 'X30-NOT-FOUND');
        Fixture.Refusal(Request, 'RecordNotFound');
        Request := Fixture.Request(PrefixTok, true);
        Request.Add('systemId', Format(Center.SystemId, 0, 4));
        Fixture.Refusal(Request, 'RecordNotFound');
        Request.Replace('systemId', '');
        Fixture.Refusal(Request, 'InvalidParameterFormat');
        Fixture.Cleanup(PrefixTok);
    end;

    [Test]
    procedure AC05_RestrictedReadAndNoToken()
    var
        LowerPermissions: Codeunit "Library - Lower Permissions";
        LogFixture: Codeunit "Mfg Reopen Fixture ori";
        MessageId: Guid;
        Request: JsonObject;
        Response: JsonObject;
        LanguageId: Integer;
        Languages: List of [Integer];
    begin
        Fixture.Seed(PrefixTok, false);
        Request := Fixture.Request(PrefixTok, false);
        Languages.Add(1033);
        Languages.Add(1039);
        foreach LanguageId in Languages do begin
            LowerPermissions.SetExactPermissionSet('BIFROST API ori');
            LowerPermissions.AddPermissionSet('D365 BASIC');
            LowerPermissions.AddPermissionSet('D365 READ');
            LowerPermissions.AddPermissionSet('Mfg Cap NoGrant ori');
            LowerPermissions.AddPermissionSet('BIFROST Read ori');
            Response := Fixture.Invoke(Request, LanguageId);
            LowerPermissions.SetOutsideO365Scope();
            Success(Response);
            LowerPermissions.SetExactPermissionSet('BIFROST API ori');
            LowerPermissions.AddPermissionSet('D365 BASIC');
            LowerPermissions.AddPermissionSet('D365 READ');
            LowerPermissions.AddPermissionSet('Mfg Cap NoGrant ori');
            Response := Data.Invoke("Message Type ori"::"Manufacturing.CapacityLoad.Get", Request, LanguageId, false, MessageId);
            LowerPermissions.SetOutsideO365Scope();
            Data.AssertRefusal(Response, 'PermissionDenied');
            LogFixture.AssertLoggedError(MessageId, 'PermissionDenied');
        end;
        Fixture.Cleanup(PrefixTok);
    end;

    [Test]
    procedure C2_HelpEnglishAndDiscoveryLocalized()
    var
        Contract: Interface "Msg Contract ori";
        Discovery: Interface "Msg Discovery ori";
        Kind: Enum "Message Type ori";
        Overview: Text;
        EnglishOverview: Text;
        EnglishDescription: Text;
        PreviousLanguage: Integer;
    begin
        Kind := Kind::"Manufacturing.CapacityLoad.Get";
        Contract := Kind;
        Discovery := Kind;
        PreviousLanguage := GlobalLanguage();
        GlobalLanguage(1033);
        Assert.IsTrue(Contract.GetOverview(EnglishOverview), 'Overview exists.');
        EnglishDescription := Discovery.GetSelectionDescription();
        GlobalLanguage(1039);
        Assert.IsTrue(Contract.GetOverview(Overview), 'Overview exists in Icelandic session.');
        Assert.AreEqual(EnglishOverview, Overview, 'Help chapters stay English.');
        Assert.AreNotEqual(EnglishDescription, Discovery.GetSelectionDescription(), 'Discovery is localized.');
        GlobalLanguage(PreviousLanguage);
    end;

    [Test]
    procedure MCPFixture_SeedsAndCleansOwnedRecords()
    var
        Marker: Record "Mfg Capacity MCP Fixture ori";
        Center: Record "Work Center";
        Machine: Record "Machine Center";
    begin
        Marker.Code := 'X30MCPW';
        Marker.Insert(true);
        Assert.IsTrue(Center.Get(Marker.Code), 'Owned center created.');
        Assert.IsTrue(Machine.Get(Marker.Code + '-M'), 'Owned machine created.');
        Marker.Stage := 1;
        Marker.Modify(true);
        Marker.Delete(true);
        Assert.IsFalse(Center.Get('X30MCPW'), 'Owned center removed.');
        Assert.IsFalse(Machine.Get('X30MCPW-M'), 'Owned machine removed.');
    end;

    local procedure Success(Response: JsonObject)
    var
        Raw: Text;
    begin
        Response.WriteTo(Raw);
        Assert.AreEqual('Success', Data.TextValue(Response, 'status'), Raw);
    end;

    local procedure AssertDates(Rows: JsonArray; Index: Integer; StartingDate: Text; EndingDate: Text)
    var
        Row: JsonToken;
    begin
        Rows.Get(Index, Row);
        Assert.AreEqual(StartingDate, Data.TextValue(Row.AsObject(), 'startingDate'), 'Clipped start.');
        Assert.AreEqual(EndingDate, Data.TextValue(Row.AsObject(), 'endingDate'), 'Clipped end.');
    end;
}
