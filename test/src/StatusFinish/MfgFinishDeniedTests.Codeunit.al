namespace Origo.Bifrost.Manufacturing.Test;

using Microsoft.Inventory.Item;
using Microsoft.Inventory.Ledger;
using Microsoft.Manufacturing.Capacity;
using Microsoft.Manufacturing.Document;
using Microsoft.Manufacturing.ProductionBOM;
using Microsoft.Manufacturing.Routing;
using Origo.Bifrost;
using System.TestLibraries.Security.AccessControl;
using System.TestLibraries.Utilities;

/// <summary>Issue #82: denied Finish and CheckFinish calls disclose no business data and change no owned records.</summary>
codeunit 97676 "Mfg Finish Denied Tests ori"
{
    Subtype = Test;
    TestPermissions = Disabled;

    var
        Data: Codeunit "Mfg Test Data ori";
        Lib: Codeunit "Mfg Status Test Lib ori";
        LogFixture: Codeunit "Mfg Reopen Fixture ori";
        LowerPermissions: Codeunit "Library - Lower Permissions";
        Assert: Codeunit "Library Assert";

    /// <summary>Executes denied Finish calls, safe controls and cleanup in both languages.</summary>
    [Test]
    procedure Scenario_AC01_AC03_AC06_FinishDenied_BothLanguages()
    begin
        CheckDeniedCall(true, 0);
    end;

    /// <summary>Executes denied CheckFinish calls without native read rights in both languages.</summary>
    [Test]
    procedure Scenario_AC02_AC03_AC06_CheckFinishDenied_BothLanguages()
    begin
        CheckDeniedCall(false, 0);
    end;

    /// <summary>Refuses CheckFinish when the header can be read but lines cannot.</summary>
    [Test]
    procedure Scenario_AC02_LineReadMissing_Refused()
    begin
        CheckDeniedCall(false, 1);
    end;

    /// <summary>Refuses CheckFinish when headers and lines can be read but components cannot.</summary>
    [Test]
    procedure Scenario_AC02_ComponentReadMissing_Refused()
    begin
        CheckDeniedCall(false, 2);
    end;

    /// <summary>Keeps unknown-key validation ahead of the native-read check.</summary>
    [Test]
    procedure Scenario_AC02_UnknownKeyPrecedesReadGate()
    var
        Request: JsonObject;
        Response: JsonObject;
        LanguageId: Integer;
        Languages: List of [Integer];
    begin
        // Unknown keys are answered before the read gate, without needing a fixture.
        Languages.Add(1033);
        Languages.Add(1039);
        foreach LanguageId in Languages do begin
            SetCheckPermissions(0);
            Request.Add('unknownKey', true);
            Response := Data.Invoke("Message Type ori"::"Manufacturing.ProductionOrder.CheckFinish", Request, LanguageId, false);
            LowerPermissions.SetOutsideO365Scope();
            Data.AssertRefusal(Response, 'UnknownParameter');
            Clear(Request);
        end;
    end;

    local procedure CheckDeniedCall(Finish: Boolean; NativeReads: Integer)
    var
        Item: Record Item;
        Order: Record "Production Order";
        Kind: Enum "Message Type ori";
        Request: JsonObject;
        Response: JsonObject;
        English: JsonObject;
        Control: JsonObject;
        MessageId: Guid;
        Languages: List of [Integer];
        LanguageId: Integer;
        Before: Text;
    begin
        // Assert the actual lowered permission before creating any committed fixture.
        if not Finish then begin
            SetCheckPermissions(NativeReads);
            AssertMissingRead(NativeReads);
            LowerPermissions.SetOutsideO365Scope();
        end;
        Lib.PrepareOrder(Item, Order, Order.Status::"Firm Planned");
        Response := Lib.ChangeStatus(Order, 'Released', 1, 1033);
        Assert.AreEqual('Success', Data.TextValue(Response, 'status'), 'Release the owned fixture.');
        Lib.ReadBack(Response, Order);
        Request := Lib.IdRequest(Order);
        Kind := Kind::"Manufacturing.ProductionOrder.CheckFinish";
        if Finish then begin
            Kind := Kind::"Manufacturing.ProductionOrder.Finish";
            // Confirmation runs before the posting gate. A valid count reaches that gate.
            Request.Add('expectedCount', 1);
        end;
        Before := OrderSnapshot(Order."No.");
        Languages.Add(1033);
        Languages.Add(1039);
        foreach LanguageId in Languages do begin
            if Finish then
                SetFinishPermissions()
            else begin
                SetCheckPermissions(NativeReads);
                AssertMissingRead(NativeReads);
            end;
            Response := Data.Invoke(Kind, Request, LanguageId, false, MessageId);
            // Read records and the log only after restoring normal rights.
            LowerPermissions.SetOutsideO365Scope();
            AssertDenied(Response, Order, Item, Finish);
            LogFixture.AssertLoggedError(MessageId, 'PermissionDenied');
            Assert.AreEqual(Before, OrderSnapshot(Order."No."), 'AC4: the denied call changes no owned native record or ledger count.');
            if LanguageId = 1033 then
                English := Response
            else begin
                Assert.AreNotEqual(Data.TextValue(English, 'error'), Data.TextValue(Response, 'error'), 'AC1/AC2: Icelandic refusal differs from English.');
                Assert.AreNotEqual(Data.TextValue(English, 'nextStep'), Data.TextValue(Response, 'nextStep'), 'AC1/AC2: Icelandic nextStep differs from English.');
            end;

            if Finish then begin
                SetFinishPermissions();
                LowerPermissions.AddPermissionSet('BIFROST MfgPost ori');
            end else begin
                SetCheckPermissions(NativeReads);
                // Restore only the omitted native roles; no posting token is added.
                AddNativePermissions();
            end;
            Control := Data.Invoke(Kind, Request, LanguageId, false);
            LowerPermissions.SetOutsideO365Scope();
            if Finish then begin
                // Missing-output acknowledgments are deliberately absent: the control cannot post.
                Assert.AreEqual('Error', Data.TextValue(Control, 'status'), 'AC5: the Finish control is refused without posting.');
                Assert.AreEqual('PreconditionFailed', Data.TextValue(Control, 'code'), 'AC5: the identical Finish request passed the posting gate.');
            end else
                Assert.AreEqual('Success', Data.TextValue(Control, 'status'), 'AC5: the identical CheckFinish request succeeds with native read rights.');
            Assert.AreEqual(Before, OrderSnapshot(Order."No."), 'AC5: the nonposting control changes no owned records.');
        end;
        CleanupFixture(Item);
    end;

    local procedure SetFinishPermissions()
    begin
        LowerPermissions.SetExactPermissionSet('BIFROST Full ori');
        AddNativePermissions();
        LowerPermissions.AddPermissionSet('Mfg NoPost Tst ori');
    end;

    local procedure AddNativePermissions()
    begin
        LowerPermissions.AddPermissionSet('D365 BASIC');
        LowerPermissions.AddPermissionSet('D365PREM MFG, EDIT');
    end;

    local procedure SetCheckPermissions(NativeReads: Integer)
    begin
        LowerPermissions.SetExactPermissionSet('BIFROST Read ori');
        LowerPermissions.AddPermissionSet('Mfg NoPost Tst ori');
        if NativeReads >= 1 then
            LowerPermissions.AddPermissionSet('Mfg Header Read ori');
        if NativeReads >= 2 then
            LowerPermissions.AddPermissionSet('Mfg Line Read ori');
    end;

    local procedure AssertMissingRead(NativeReads: Integer)
    var
        Order: Record "Production Order";
        Line: Record "Prod. Order Line";
        Component: Record "Prod. Order Component";
    begin
        Assert.AreEqual(NativeReads >= 1, Order.ReadPermission(), 'AC2: lowered Production Order ReadPermission must match the omitted native right.');
        Assert.AreEqual(NativeReads >= 2, Line.ReadPermission(), 'AC2: lowered Prod. Order Line ReadPermission must match the omitted native right.');
        Assert.IsFalse(Component.ReadPermission(), 'AC2: lowered Prod. Order Component ReadPermission must be false.');
    end;

    local procedure AssertDenied(Response: JsonObject; Order: Record "Production Order"; Item: Record Item; Finish: Boolean)
    var
        Raw: Text;
        Name: Text;
        ForbiddenNames: List of [Text];
    begin
        Data.AssertRefusal(Response, 'PermissionDenied');
        Assert.AreNotEqual('', Data.TextValue(Response, 'error'), 'The refusal explains the missing permission.');
        Assert.AreNotEqual('', Data.TextValue(Response, 'nextStep'), 'The refusal provides a next step.');
        Response.WriteTo(Raw);
        Assert.AreEqual(Finish, Raw.Contains('BIFROST MfgPost ori'), 'Only Finish requires the posting token.');
        Assert.IsFalse(Raw.Contains(Order."No."), 'AC3: no production order number is disclosed.');
        Assert.IsFalse(Raw.Contains(Item."No."), 'AC3: no item number is disclosed.');
        ForbiddenNames.Add('no');
        ForbiddenNames.Add('itemNo');
        ForbiddenNames.Add('lines');
        ForbiddenNames.Add('components');
        ForbiddenNames.Add('blockers');
        ForbiddenNames.Add('warnings');
        ForbiddenNames.Add('canFinish');
        foreach Name in ForbiddenNames do
            Assert.IsFalse(Raw.Contains('"' + Name + '":'), 'AC3: no business data property: ' + Name);
    end;

    local procedure OrderSnapshot(OrderNo: Code[20]) Result: Text
    var
        Order: Record "Production Order";
        Line: Record "Prod. Order Line";
        Component: Record "Prod. Order Component";
        Routing: Record "Prod. Order Routing Line";
        ItemEntry: Record "Item Ledger Entry";
        ValueEntry: Record "Value Entry";
        CapacityEntry: Record "Capacity Ledger Entry";
        Rows: RecordRef;
        Counts: JsonArray;
        CountsText: Text;
    begin
        // Include all statuses and every stored field, so a status change or edited child cannot hide behind equal counts.
        Order.SetRange("No.", OrderNo);
        Rows.GetTable(Order);
        Result := RecordSnapshot(Rows);
        Line.SetRange("Prod. Order No.", OrderNo);
        Rows.GetTable(Line);
        Result += RecordSnapshot(Rows);
        Component.SetRange("Prod. Order No.", OrderNo);
        Rows.GetTable(Component);
        Result += RecordSnapshot(Rows);
        Routing.SetRange("Prod. Order No.", OrderNo);
        Rows.GetTable(Routing);
        Result += RecordSnapshot(Rows);
        ItemEntry.SetRange("Order Type", ItemEntry."Order Type"::Production);
        ItemEntry.SetRange("Order No.", OrderNo);
        ValueEntry.SetRange("Order Type", ValueEntry."Order Type"::Production);
        ValueEntry.SetRange("Order No.", OrderNo);
        CapacityEntry.SetRange("Order Type", CapacityEntry."Order Type"::Production);
        CapacityEntry.SetRange("Order No.", OrderNo);
        Counts.Add(ItemEntry.Count());
        Counts.Add(ValueEntry.Count());
        Counts.Add(CapacityEntry.Count());
        Counts.WriteTo(CountsText);
        Result += CountsText;
    end;

    local procedure RecordSnapshot(var Rows: RecordRef) Result: Text
    var
        ValueField: FieldRef;
        Values: JsonArray;
        Index: Integer;
        EnumOrdinal: Integer;
    begin
        Values.Add(Rows.Number);
        if Rows.FindSet() then
            repeat
                for Index := 1 to Rows.FieldCount do begin
                    ValueField := Rows.FieldIndex(Index);
                    if ValueField.Class = FieldClass::Normal then
                        if ValueField.IsEnum then begin
                            EnumOrdinal := ValueField.Value;
                            Values.Add(EnumOrdinal);
                        end else
                            Values.Add(Format(ValueField.Value, 0, 9));
                end;
            until Rows.Next() = 0;
        Values.WriteTo(Result);
        Rows.Close();
    end;

    local procedure CleanupFixture(Item: Record Item)
    var
        Order: Record "Production Order";
        ComponentItem: Record Item;
        BOM: Record "Production BOM Header";
        BOMLine: Record "Production BOM Line";
        Routing: Record "Routing Header";
        ComponentNo: Code[20];
        ItemNo: Code[20];
    begin
        ItemNo := Item."No.";
        BOMLine.SetRange("Production BOM No.", Item."Production BOM No.");
        BOMLine.SetRange(Type, BOMLine.Type::Item);
        Assert.IsTrue(BOMLine.FindFirst(), 'The fixture owns a component item.');
        ComponentNo := BOMLine."No.";
        Lib.Cleanup(ItemNo);
        // Remove references before deleting both owned items. No ledger posting occurred.
        Item.Delete(true);
        if BOM.Get(Item."Production BOM No.") then begin
            BOMLine.SetRange(Type);
            BOMLine.DeleteAll(false);
            BOM.Delete(false);
        end;
        if Routing.Get(Item."Routing No.") then begin
            Routing.Validate(Status, Routing.Status::"Under Development");
            Routing.Modify(true);
            Routing.Delete(true);
        end;
        ComponentItem.Get(ComponentNo);
        ComponentItem.Delete(true);
        Commit();
        Order.SetRange("Source No.", ItemNo);
        Assert.RecordIsEmpty(Order);
        Assert.IsFalse(Item.Get(ItemNo), 'AC6: the owned manufactured item is removed.');
        Assert.IsFalse(ComponentItem.Get(ComponentNo), 'AC6: the owned component item is removed.');
    end;
}
