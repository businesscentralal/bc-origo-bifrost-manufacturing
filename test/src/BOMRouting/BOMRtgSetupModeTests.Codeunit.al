namespace Origo.Bifrost.Manufacturing.Test;

using Microsoft.Inventory.Item;
using Microsoft.Manufacturing.Document;
using Microsoft.Manufacturing.ProductionBOM;
using Microsoft.Manufacturing.Routing;
using Origo.Bifrost;
using Origo.Bifrost.Manufacturing;
using System.TestLibraries.Utilities;

/// <summary>
/// Issue 97: Data.Records.Set writes Status of production BOMs, routings and their versions in setup mode, with the
/// standard checks. Outside setup mode and for production orders the refusal is unchanged. All calls go through the dispatcher.
/// </summary>
codeunit 97697 "BOM Rtg Setup Mode Tests ori"
{
    Subtype = Test;
    TestPermissions = Disabled;

    var
        Assert: Codeunit "Library Assert";
        Lib: Codeunit "BOM Routing Test Lib ori";
        SetupModeLib: Codeunit "BOM Rtg Setup Mode Lib ori";
        BomHeaderTok: Label 'Production BOM Header', Locked = true;
        BomVersionTok: Label 'Production BOM Version', Locked = true;
        RoutingHeaderTok: Label 'Routing Header', Locked = true;
        RoutingVersionTok: Label 'Routing Version', Locked = true;

    [Test]
    procedure I97_AC1_StatusIsWrittenOnAllFourTables()
    var
        DocumentNo: Code[20];
        TableName: Text;
    begin
        // [GIVEN] A valid production BOM and routing, each with one version
        DocumentNo := CreateValidDocuments();

        // [THEN] Every open status is stored, and no answer names the dedicated type
        foreach TableName in FourTables() do begin
            WriteAndCheck(TableName, DocumentNo, 'Certified');
            WriteAndCheck(TableName, DocumentNo, 'Under Development');
            WriteAndCheck(TableName, DocumentNo, 'New');
        end;
        Assert.IsFalse(SetupModeLib.IsLeftOn(), 'The helper restores setup mode.');
        Lib.SweepAndAssert();
    end;

    [Test]
    procedure I97_AC1_RestrictedRoleCertifiesAllFourTables()
    var
        DocumentNo: Code[20];
        TableName: Text;
        Response: JsonObject;
    begin
        DocumentNo := CreateValidDocuments();
        foreach TableName in FourTables() do begin
            Response := SetupModeLib.SendInSetupModeWithRestrictedRole(Enum::"Message Type ori"::"Data.Records.Set", StatusRequest(TableName, DocumentNo, 'Certified'));
            Lib.AssertSuccess(Response);
            Assert.AreEqual('Certified', StoredStatus(TableName, DocumentNo, 'V1'), TableName);
        end;
        Lib.SweepAndAssert();
    end;

    [Test]
    procedure I97_AC1_NewBomWithStatusIsCheckedAndCertified()
    var
        Header: Record "Production BOM Header";
        BomNo: Code[20];
        Response: JsonObject;
    begin
        // [WHEN] A new header is sent as Certified without a unit of measure
        Lib.Sweep();
        Lib.EnsureUnitOfMeasure();
        BomNo := Lib.NewNo();
        Response := SendRecords(NewBomRequest(BomNo, false));

        // [THEN] Business Central refuses it and the new header is rolled back
        AssertStandardRefusal(Response);
        Assert.IsFalse(Header.Get(BomNo), 'The refused header is not stored.');

        // [THEN] With a unit of measure the same request certifies the new header
        Lib.AssertSuccess(SendRecords(NewBomRequest(BomNo, true)));
        Header.Get(BomNo);
        Assert.AreEqual(Header.Status::Certified, Header.Status, 'new header');
        Lib.SweepAndAssert();
    end;

    [Test]
    procedure I97_AC1_InvalidRecordsAreRefusedAtCertification()
    var
        BomVersion: Record "Production BOM Version";
        DocumentNo: Code[20];
        TableName: Text;
    begin
        // [GIVEN] A BOM and a BOM version without a unit of measure, and routings whose operation has no work center
        Lib.Sweep();
        DocumentNo := Lib.NewNo();
        Lib.CreateBomHeader(DocumentNo, Enum::"BOM Status"::New, false);
        Lib.CreateBomVersion(DocumentNo, 'V1', Enum::"BOM Status"::New);
        BomVersion.Get(DocumentNo, 'V1');
        BomVersion."Unit of Measure Code" := '';
        BomVersion.Modify(false);
        Lib.CreateRoutingHeader(DocumentNo, Enum::"Routing Status"::New, false);
        Lib.CreateRoutingLine(DocumentNo, '', '10', '', '');
        Lib.CreateRoutingVersion(DocumentNo, 'V1', Enum::"Routing Status"::New);
        Lib.CreateRoutingLine(DocumentNo, 'V1', '10', '', '');

        // [THEN] The standard check refuses each of them and the status is unchanged
        foreach TableName in FourTables() do begin
            AssertStandardRefusal(SendRecords(StatusRequest(TableName, DocumentNo, 'Certified')));
            Assert.AreEqual('New', StoredStatus(TableName, DocumentNo, 'V1'), TableName);
        end;
        Lib.SweepAndAssert();
    end;

    [Test]
    procedure I97_ClosedIsRefusedOnHeaders()
    var
        DocumentNo: Code[20];
        TableName: Text;
        Response: JsonObject;
    begin
        DocumentNo := CreateValidDocuments();

        // No confirm handler: a question from Business Central would fail this test
        foreach TableName in HeaderTables() do begin
            Response := SendRecords(StatusRequest(TableName, DocumentNo, 'Closed'));
            Lib.AssertRefusal(Response, 'InvalidParameter', Lib.ExpectedText('can only be closed on its page in Business Central', 'Aðeins er hægt að loka'));
            Assert.IsTrue(Lib.GetText(Response, 'nextStep').Contains(Lib.ExpectedText('page in Business Central', 'Opnaðu síðu')), 'nextStep names the page: ' + Lib.GetText(Response, 'nextStep'));
            AssertNoHint(Response);
            Assert.AreEqual('New', StoredStatus(TableName, DocumentNo, ''), TableName);
        end;
        Assert.AreEqual('New', StoredStatus(BomVersionTok, DocumentNo, 'V1'), 'BOM version');
        Assert.AreEqual('New', StoredStatus(RoutingVersionTok, DocumentNo, 'V1'), 'routing version');
        Lib.SweepAndAssert();
    end;

    [Test]
    [HandlerFunctions('DeclineCloseHandler')]
    procedure I97_ClosedAgainChangesNothing()
    var
        BomHeader: Record "Production BOM Header";
        RoutingHeader: Record "Routing Header";
        DocumentNo: Code[20];
        TableName: Text;
    begin
        // [GIVEN] Two headers that are already closed
        DocumentNo := CreateValidDocuments();
        BomHeader.Get(DocumentNo);
        BomHeader.Status := BomHeader.Status::Closed;
        BomHeader.Modify(false);
        RoutingHeader.Get(DocumentNo);
        RoutingHeader.Status := RoutingHeader.Status::Closed;
        RoutingHeader.Modify(false);

        // [THEN] Closed again succeeds, and neither the header nor its version changes
        foreach TableName in HeaderTables() do begin
            Lib.AssertSuccess(SendRecords(StatusRequest(TableName, DocumentNo, 'Closed')));
            Assert.AreEqual('Closed', StoredStatus(TableName, DocumentNo, ''), TableName);
        end;
        Assert.AreEqual('New', StoredStatus(BomVersionTok, DocumentNo, 'V1'), 'BOM version');
        Assert.AreEqual('New', StoredStatus(RoutingVersionTok, DocumentNo, 'V1'), 'routing version');
        Lib.SweepAndAssert();
    end;

    [Test]
    procedure I97_ClosedIsWrittenOnVersions()
    var
        DocumentNo: Code[20];
    begin
        DocumentNo := CreateValidDocuments();
        WriteAndCheck(BomVersionTok, DocumentNo, 'Closed');
        WriteAndCheck(RoutingVersionTok, DocumentNo, 'Closed');
        Assert.AreEqual('New', StoredStatus(BomHeaderTok, DocumentNo, ''), 'BOM header');
        Assert.AreEqual('New', StoredStatus(RoutingHeaderTok, DocumentNo, ''), 'routing header');
        Lib.SweepAndAssert();
    end;

    [Test]
    procedure I97_FailedBatchLeavesTheFirstVersionUnchanged()
    var
        BomVersion: Record "Production BOM Version";
        DocumentNo: Code[20];
        TableName: Text;
        Request: JsonObject;
        Records: JsonArray;
    begin
        // [GIVEN] A valid version V1 and an invalid version V2 of each kind
        DocumentNo := CreateValidDocuments();
        Lib.CreateBomVersion(DocumentNo, 'V2', Enum::"BOM Status"::New);
        BomVersion.Get(DocumentNo, 'V2');
        BomVersion."Unit of Measure Code" := '';
        BomVersion.Modify(false);
        Lib.CreateRoutingVersion(DocumentNo, 'V2', Enum::"Routing Status"::New);
        Lib.CreateRoutingLine(DocumentNo, 'V2', '10', '', '');

        // [THEN] One request with both (Omit Commit off) is refused, and V1 is rolled back with V2
        foreach TableName in VersionTables() do begin
            Clear(Records);
            Clear(Request);
            Records.Add(StatusRecord(RecordId(TableName, DocumentNo, 'V1'), 'Status', 'Certified'));
            Records.Add(StatusRecord(RecordId(TableName, DocumentNo, 'V2'), 'Status', 'Certified'));
            Request.Add('tableName', TableName);
            Request.Add('data', Records);
            AssertStandardRefusal(SendRecords(Request));
            Assert.AreEqual('New', StoredStatus(TableName, DocumentNo, 'V1'), 'first record ' + TableName);
            Assert.AreEqual('New', StoredStatus(TableName, DocumentNo, 'V2'), 'second record ' + TableName);
        end;
        Lib.SweepAndAssert();
    end;

    [Test]
    procedure I97_AC2_WithoutSetupMode_IsRefusedWithHint()
    begin
        AssertRefusedOutsideSetupMode(false, false);
    end;

    [Test]
    procedure I97_AC2_ExpiredWindow_IsRefusedWithHint()
    begin
        AssertRefusedOutsideSetupMode(false, true);
    end;

    [Test]
    procedure I97_AC2_SourceApprovedBeforeTheWindow_IsRefusedWithHint()
    begin
        AssertRefusedOutsideSetupMode(true, false);
    end;

    [Test]
    procedure I97_AC3_ProductionOrderStatusFieldsStayRefused()
    var
        Item: Record Item;
        Order: Record "Production Order";
        StatusLib: Codeunit "Mfg Status Test Lib ori";
        Request: JsonObject;
        Records: JsonArray;
        Response: JsonObject;
        FieldName: Text;
        Before: Text;
    begin
        StatusLib.PrepareOrder(Item, Order, Order.Status::Planned);
        Commit();
        Before := Format(Order);
        foreach FieldName in 'Status,Reopened,FinishedDate'.Split(',') do begin
            Clear(Records);
            Clear(Request);
            Records.Add(StatusRecord(Order.SystemId, FieldName, OrderFieldValue(FieldName)));
            Request.Add('tableName', 'Production Order');
            Request.Add('data', Records);
            Response := SendRecords(Request);
            Lib.AssertRefusal(Response, 'PermissionDenied', FieldName);
            Assert.IsTrue(Lib.GetText(Response, 'nextStep').Contains('Manufacturing.ProductionOrder.ChangeStatus'), 'hint for ' + FieldName);
        end;
        Order.Get(Order.Status, Order."No.");
        Assert.AreEqual(Before, Format(Order), 'The order is unchanged.');
        StatusLib.Cleanup(Item."No.");
    end;

    [Test]
    procedure I97_FieldAccessRowStillRefuses()
    var
        FieldAccess: RecordRef;
        DocumentNo: Code[20];
        RestrictionType: Integer;
        Response: JsonObject;
    begin
        DocumentNo := CreateValidDocuments();

        // [GIVEN] An explicit Field Access row of this user on Status: 0 = Both, 2 = Write
        foreach RestrictionType in RestrictionTypes() do begin
            FieldAccess.Open(10077889);
            FieldAccess.Init();
            FieldAccess.Field(1).Value(UserSecurityId());
            FieldAccess.Field(2).Value(Database::"Production BOM Header");
            FieldAccess.Field(3).Value(45);
            FieldAccess.Field(10).Value(RestrictionType);
            FieldAccess.Insert(false);
            Commit();

            Response := SendRecords(StatusRequest(BomHeaderTok, DocumentNo, 'Certified'));

            FieldAccess.Delete(false);
            FieldAccess.Close();
            Commit();
            // Foundation answers a field that a Field Access row closes, and that has no hint, as a field that cannot be written
            Lib.AssertRefusal(Response, 'InvalidParameter', 'data[0].fields.Status');
            AssertNoHint(Response);
            Assert.AreEqual('New', StoredStatus(BomHeaderTok, DocumentNo, ''), 'status unchanged');
        end;
        Lib.SweepAndAssert();
    end;

    [Test]
    procedure I97_SetStatusKeepsItsContractInSetupMode()
    var
        DocumentNo: Code[20];
        Request: JsonObject;
        Response: JsonObject;
    begin
        DocumentNo := CreateValidDocuments();
        Request.Add('no', DocumentNo);
        Request.Add('versionCode', 'V1');
        Request.Add('status', 'Certified');
        Lib.AssertSuccess(SetupModeLib.SendInSetupMode(Enum::"Message Type ori"::"Manufacturing.ProductionBOM.SetStatus", Request));
        Lib.AssertSuccess(SetupModeLib.SendInSetupMode(Enum::"Message Type ori"::"Manufacturing.Routing.SetStatus", Request));
        Assert.AreEqual('Certified', StoredStatus(BomVersionTok, DocumentNo, 'V1'), 'BOM version');
        Assert.AreEqual('Certified', StoredStatus(RoutingVersionTok, DocumentNo, 'V1'), 'routing version');

        Request.Replace('status', 'Closed');
        Response := SetupModeLib.SendInSetupMode(Enum::"Message Type ori"::"Manufacturing.ProductionBOM.SetStatus", Request);
        Lib.AssertRefusal(Response, 'InvalidParameter', 'Certified');
        Lib.SweepAndAssert();
    end;

    [Test]
    procedure I97_AC4_ScopeTextNamesWhatOpensAndWhatStaysClosed()
    var
        SetupMode: Codeunit "Bifrost Setup Mode ori";
        ScopeText: TextBuilder;
        Expected: Text;
    begin
        ScopeText.AppendLine('XMFG8 earlier line');
        SetupMode.OnCollectSetupModeScope(ScopeText);
        Assert.IsTrue(ScopeText.ToText().StartsWith('XMFG8 earlier line'), 'Earlier lines are kept.');
        foreach Expected in Lib.ExpectedText(
            'Bifrost Manufacturing:|Status on production BOMs and routings and on their versions|cannot be closed this way|Status, Reopened and Finished Date on production orders stay closed',
            'Bifröst - framleiðsla:|stöðu framleiðsluefnislista og vinnsluleiða og útgáfna þeirra|Ekki er hægt að loka haus|Reitirnir Staða, Enduropnað og Lokið dags. á framleiðslupöntunum eru áfram lokaðir').Split('|')
        do
            Assert.IsTrue(ScopeText.ToText().Contains(Expected), 'Scope text must contain ''' + Expected + ''': ' + ScopeText.ToText());
    end;

    [Test]
    procedure I97_AC4_HelpStatesTheSetupModeRule()
    var
        ContractMgt: Codeunit "Msg Contract Mgt ori";
        Contract: JsonObject;
        ContractText: Text;
    begin
        Assert.IsTrue(ContractMgt.GetContract(Enum::"Message Type ori"::"Manufacturing.ProductionBOM.SetStatus", Contract), 'contract');
        Contract.WriteTo(ContractText);
        Assert.IsTrue(ContractText.Contains('Status on these four tables is refused there outside setup mode.'), 'related');
        Assert.IsTrue(ContractText.Contains('While setup mode is active for the approved session source, Data.Records.Set writes Status'), 'notes');
        Assert.IsTrue(ContractText.Contains('still refused on a header'), 'closed limit');

        Clear(Contract);
        Assert.IsTrue(ContractMgt.GetContract(Enum::"Message Type ori"::"Manufacturing.Routing.CopyVersion", Contract), 'copy contract');
        Contract.WriteTo(ContractText);
        Assert.IsTrue(ContractText.Contains('Status on these tables is refused there outside setup mode.'), 'copy related');
    end;

    [ConfirmHandler]
    procedure DeclineCloseHandler(Question: Text[1024]; var Reply: Boolean)
    begin
        Reply := false;
    end;

    local procedure AssertRefusedOutsideSetupMode(WindowOpen: Boolean; WindowExpired: Boolean)
    var
        DocumentNo: Code[20];
        TableName: Text;
        Hint: Text;
        Response: JsonObject;
    begin
        DocumentNo := CreateValidDocuments();
        foreach TableName in FourTables() do begin
            Response := SetupModeLib.SetStatusOutsideSetupMode(WindowOpen, WindowExpired, TableName, RecordId(TableName, DocumentNo, 'V1'), 'Certified');
            Hint := 'Manufacturing.Routing.SetStatus';
            if TableName.StartsWith('Production') then
                Hint := 'Manufacturing.ProductionBOM.SetStatus';
            Lib.AssertRefusal(Response, 'PermissionDenied', 'Status');
            Assert.IsTrue(Lib.GetText(Response, 'nextStep').Contains(Hint), 'hint for ' + TableName);
            Assert.AreEqual('New', StoredStatus(TableName, DocumentNo, 'V1'), TableName);
        end;
        Assert.IsFalse(SetupModeLib.IsLeftOn(), 'The helper restores setup mode.');
        Lib.SweepAndAssert();
    end;

    local procedure WriteAndCheck(TableName: Text; DocumentNo: Code[20]; NewStatus: Text)
    var
        Response: JsonObject;
    begin
        Response := SendRecords(StatusRequest(TableName, DocumentNo, NewStatus));
        Lib.AssertSuccess(Response);
        AssertNoHint(Response);
        Assert.AreEqual(NewStatus, StoredStatus(TableName, DocumentNo, 'V1'), TableName);
    end;

    local procedure AssertNoHint(Response: JsonObject)
    var
        ResponseText: Text;
    begin
        Response.WriteTo(ResponseText);
        Assert.IsFalse(ResponseText.Contains('SetStatus'), 'No hint to the dedicated type: ' + ResponseText);
    end;

    local procedure AssertStandardRefusal(Response: JsonObject)
    begin
        Lib.AssertRefusal(Response, 'BusinessCentralError', '');
    end;

    local procedure SendRecords(Request: JsonObject): JsonObject
    begin
        exit(SetupModeLib.SendInSetupMode(Enum::"Message Type ori"::"Data.Records.Set", Request));
    end;

    local procedure StatusRequest(TableName: Text; DocumentNo: Code[20]; NewStatus: Text) Request: JsonObject
    var
        Records: JsonArray;
    begin
        Records.Add(StatusRecord(RecordId(TableName, DocumentNo, 'V1'), 'Status', NewStatus));
        Request.Add('tableName', TableName);
        Request.Add('data', Records);
    end;

    local procedure StatusRecord(SystemId: Guid; FieldName: Text; NewValue: Text) RecordJson: JsonObject
    var
        Fields: JsonObject;
    begin
        Fields.Add(FieldName, NewValue);
        RecordJson.Add('id', Format(SystemId, 0, 4));
        RecordJson.Add('fields', Fields);
    end;

    local procedure NewBomRequest(BomNo: Code[20]; WithUnitOfMeasure: Boolean) Request: JsonObject
    var
        PrimaryKey: JsonObject;
        Fields: JsonObject;
        RecordJson: JsonObject;
        Records: JsonArray;
    begin
        PrimaryKey.Add('No_', BomNo);
        Fields.Add('Description', BomNo);
        if WithUnitOfMeasure then
            Fields.Add('UnitofMeasureCode', 'XMFG8');
        Fields.Add('Status', 'Certified');
        RecordJson.Add('primaryKey', PrimaryKey);
        RecordJson.Add('fields', Fields);
        Records.Add(RecordJson);
        Request.Add('tableName', BomHeaderTok);
        Request.Add('data', Records);
    end;

    local procedure CreateValidDocuments() DocumentNo: Code[20]
    begin
        Lib.Sweep();
        DocumentNo := Lib.NewNo();
        Lib.CreateItem(DocumentNo, '', '');
        Lib.CreateBomHeader(DocumentNo, Enum::"BOM Status"::New, true);
        Lib.CreateBomLine(DocumentNo, '', 10000, Enum::"Production BOM Line Type"::Item, DocumentNo);
        Lib.CreateBomVersion(DocumentNo, 'V1', Enum::"BOM Status"::New);
        Lib.CreateBomLine(DocumentNo, 'V1', 10000, Enum::"Production BOM Line Type"::Item, DocumentNo);
        Lib.CreateWorkCenter(DocumentNo);
        Lib.CreateRoutingHeader(DocumentNo, Enum::"Routing Status"::New, false);
        Lib.CreateRoutingLine(DocumentNo, '', '10', DocumentNo, '');
        Lib.CreateRoutingVersion(DocumentNo, 'V1', Enum::"Routing Status"::New);
        Lib.CreateRoutingLine(DocumentNo, 'V1', '10', DocumentNo, '');
        Commit();
    end;

    local procedure RecordId(TableName: Text; DocumentNo: Code[20]; VersionCode: Code[20]): Guid
    var
        BomHeader: Record "Production BOM Header";
        BomVersion: Record "Production BOM Version";
        RoutingHeader: Record "Routing Header";
        RoutingVersion: Record "Routing Version";
    begin
        case TableName of
            BomHeaderTok:
                begin
                    BomHeader.Get(DocumentNo);
                    exit(BomHeader.SystemId);
                end;
            BomVersionTok:
                begin
                    BomVersion.Get(DocumentNo, VersionCode);
                    exit(BomVersion.SystemId);
                end;
            RoutingHeaderTok:
                begin
                    RoutingHeader.Get(DocumentNo);
                    exit(RoutingHeader.SystemId);
                end;
            RoutingVersionTok:
                begin
                    RoutingVersion.Get(DocumentNo, VersionCode);
                    exit(RoutingVersion.SystemId);
                end;
        end;
    end;

    local procedure StoredStatus(TableName: Text; DocumentNo: Code[20]; VersionCode: Code[20]): Text
    var
        BomHeader: Record "Production BOM Header";
        BomVersion: Record "Production BOM Version";
        RoutingHeader: Record "Routing Header";
        RoutingVersion: Record "Routing Version";
    begin
        case TableName of
            BomHeaderTok:
                begin
                    BomHeader.Get(DocumentNo);
                    exit(StatusName(BomHeader.Status.AsInteger()));
                end;
            BomVersionTok:
                begin
                    BomVersion.Get(DocumentNo, VersionCode);
                    exit(StatusName(BomVersion.Status.AsInteger()));
                end;
            RoutingHeaderTok:
                begin
                    RoutingHeader.Get(DocumentNo);
                    exit(StatusName(RoutingHeader.Status.AsInteger()));
                end;
            RoutingVersionTok:
                begin
                    RoutingVersion.Get(DocumentNo, VersionCode);
                    exit(StatusName(RoutingVersion.Status.AsInteger()));
                end;
        end;
    end;

    local procedure StatusName(Ordinal: Integer): Text
    begin
        // BOM Status and Routing Status share these ordinals
        exit(SelectStr(Ordinal + 1, 'New,Certified,Under Development,Closed'));
    end;

    local procedure OrderFieldValue(FieldName: Text): Text
    begin
        case FieldName of
            'Status':
                exit('Released');
            'FinishedDate':
                exit(Format(WorkDate(), 0, 9));
        end;
        exit('true');
    end;

    local procedure FourTables() Names: List of [Text]
    begin
        Names := HeaderTables();
        Names.AddRange(VersionTables());
    end;

    local procedure HeaderTables() Names: List of [Text]
    begin
        Names.Add(BomHeaderTok);
        Names.Add(RoutingHeaderTok);
    end;

    local procedure VersionTables() Names: List of [Text]
    begin
        Names.Add(BomVersionTok);
        Names.Add(RoutingVersionTok);
    end;

    local procedure RestrictionTypes() Types: List of [Integer]
    begin
        Types.Add(0);
        Types.Add(2);
    end;
}
