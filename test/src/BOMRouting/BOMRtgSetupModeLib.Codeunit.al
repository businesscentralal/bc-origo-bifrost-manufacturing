namespace Origo.Bifrost.Manufacturing.Test;

using Origo.Bifrost;
using System.TestLibraries.Utilities;

/// <summary>
/// Sends one Data.Records.Set request while the company window and the approved source XMFG8 are in a chosen state (#97).
/// Foundation offers no public way to turn setup mode on, so this test-only helper writes the fields its own check reads,
/// through RecordRef. The request runs in this codeunit's OnRun. The earlier values are therefore put back before any
/// assertion, also when the request itself fails.
/// </summary>
codeunit 97698 "BOM Rtg Setup Mode Lib ori"
{
    Access = Internal;

    var
        Lib: Codeunit "BOM Routing Test Lib ori";
        LowerPermissions: Codeunit "Library - Lower Permissions";
        GlobalRequest: JsonObject;
        GlobalResponse: JsonObject;
        GlobalMessageType: Enum "Message Type ori";
        FieldTableName: Text;
        FieldName: Text;
        FieldValue: Text;
        FieldSystemId: Guid;
        UseRestrictedRole: Boolean;
        SavedSetup: Dictionary of [Integer, Text];
        SavedSource: Dictionary of [Integer, Text];
        SourceExisted: Boolean;
        SetupExisted: Boolean;
        SourceTok: Label 'XMFG8', Locked = true;

    trigger OnRun()
    begin
        if UseRestrictedRole then begin
            LowerPermissions.SetOutsideO365Scope();
            LowerPermissions.SetExactPermissionSet('BIFROST Full ori');
            LowerPermissions.AddPermissionSet('BOM Rtg NoGrant ori');
            LowerPermissions.AddPermissionSet('D365 BASIC');
            LowerPermissions.AddPermissionSet('D365 READ');
            LowerPermissions.AddPermissionSet('D365PREM MFG, EDIT');
        end;
        if FieldTableName <> '' then
            GlobalResponse := Lib.SetField(FieldTableName, FieldSystemId, FieldName, FieldValue)
        else
            GlobalResponse := Lib.Invoke(GlobalMessageType, GlobalRequest, false);
    end;

    /// <summary>Sends the request with an open window and a source approved in it.</summary>
    /// <param name="MessageType">The message type.</param>
    /// <param name="Request">The request.</param>
    /// <returns>The answer.</returns>
    procedure SendInSetupMode(MessageType: Enum "Message Type ori"; Request: JsonObject): JsonObject
    begin
        exit(Send(MessageType, Request, false));
    end;

    /// <summary>As SendInSetupMode, with only the Bifrost and manufacturing roles of a normal caller.</summary>
    /// <param name="MessageType">The message type.</param>
    /// <param name="Request">The request.</param>
    /// <returns>The answer.</returns>
    procedure SendInSetupModeWithRestrictedRole(MessageType: Enum "Message Type ori"; Request: JsonObject): JsonObject
    begin
        exit(Send(MessageType, Request, true));
    end;

    /// <summary>Writes one field while setup mode is not active for the source, in one of three ways.</summary>
    /// <param name="WindowOpen">True for an open company window.</param>
    /// <param name="WindowExpired">True for a window whose end time has passed, with a source approved in it.</param>
    /// <param name="TableName">The table.</param>
    /// <param name="SystemId">The record.</param>
    /// <param name="NewValue">The status to write.</param>
    /// <returns>The answer.</returns>
    procedure SetStatusOutsideSetupMode(WindowOpen: Boolean; WindowExpired: Boolean; TableName: Text; SystemId: Guid; NewValue: Text): JsonObject
    var
        EndTime: DateTime;
    begin
        FieldTableName := TableName;
        FieldSystemId := SystemId;
        FieldName := 'Status';
        FieldValue := NewValue;
        UseRestrictedRole := false;
        SaveState();
        EndTime := CurrentDateTime() + 3600000;
        if WindowExpired then
            EndTime := CurrentDateTime() - 60000;
        SetWindow(WindowOpen or WindowExpired, EndTime);
        // Without an expired window the source is one that was approved earlier: it has an approval time and no setup flag.
        SetSource(WindowExpired, EndTime);
        exit(RunAndRestore());
    end;

    local procedure Send(MessageType: Enum "Message Type ori"; Request: JsonObject; Restricted: Boolean): JsonObject
    var
        EndTime: DateTime;
    begin
        FieldTableName := '';
        GlobalMessageType := MessageType;
        GlobalRequest := Request;
        UseRestrictedRole := Restricted;
        SaveState();
        EndTime := CurrentDateTime() + 3600000;
        SetWindow(true, EndTime);
        SetSource(true, EndTime);
        exit(RunAndRestore());
    end;

    local procedure RunAndRestore(): JsonObject
    var
        Runner: Codeunit "BOM Rtg Setup Mode Lib ori";
        ErrorText: Text;
        Succeeded: Boolean;
    begin
        Commit();
        Runner.CopyRequest(GlobalMessageType, GlobalRequest, FieldTableName, FieldSystemId, FieldName, FieldValue, UseRestrictedRole);
        Succeeded := Runner.Run();
        if not Succeeded then
            ErrorText := GetLastErrorText();
        if UseRestrictedRole then
            LowerPermissions.SetOutsideO365Scope();
        RestoreState();
        Commit();
        if not Succeeded then
            Error(ErrorText);
        exit(Runner.GetResponse());
    end;

    internal procedure CopyRequest(MessageType: Enum "Message Type ori"; Request: JsonObject; TableName: Text; SystemId: Guid; Name: Text; NewValue: Text; Restricted: Boolean)
    begin
        GlobalMessageType := MessageType;
        GlobalRequest := Request;
        FieldTableName := TableName;
        FieldSystemId := SystemId;
        FieldName := Name;
        FieldValue := NewValue;
        UseRestrictedRole := Restricted;
    end;

    internal procedure GetResponse(): JsonObject
    begin
        exit(GlobalResponse);
    end;

    local procedure SetWindow(IsOn: Boolean; EndTime: DateTime)
    var
        Setup: RecordRef;
    begin
        Setup.Open(Database::"Setup ori");
        if not Setup.FindFirst() then begin
            Setup.Init();
            Setup.Insert(false);
        end;
        Setup.Field(39).Value(IsOn);
        Setup.Field(40).Value(EndTime - 7200000);
        Setup.Field(41).Value(EndTime);
        Setup.Modify(false);
    end;

    local procedure SetSource(InSetupMode: Boolean; EndTime: DateTime)
    var
        Source: RecordRef;
    begin
        if not FindSource(Source) then begin
            Source.Init();
            Source.Field(1).Value(UserSecurityId());
            Source.Field(2).Value(SourceTok);
            Source.Insert(false);
        end;
        Source.Field(3).Value(EndTime - 7000000);
        Source.Field(8).Value(InSetupMode);
        if InSetupMode then
            Source.Field(9).Value(EndTime)
        else
            Source.Field(9).Value(0DT);
        Source.Modify(false);
    end;

    local procedure FindSource(var Source: RecordRef): Boolean
    begin
        // 10078327 is Approved Session Source ori, which is internal to Foundation
        Source.Open(10078327);
        Source.Field(1).SetRange(UserSecurityId());
        Source.Field(2).SetRange(SourceTok);
        exit(Source.FindFirst());
    end;

    local procedure SaveState()
    var
        Setup: RecordRef;
        Source: RecordRef;
    begin
        Clear(SavedSetup);
        Clear(SavedSource);
        Setup.Open(Database::"Setup ori");
        SetupExisted := Setup.FindFirst();
        if SetupExisted then
            SaveFields(Setup, '39,40,41', SavedSetup);
        SourceExisted := FindSource(Source);
        if SourceExisted then
            SaveFields(Source, '3,8,9', SavedSource);
    end;

    local procedure RestoreState()
    var
        Setup: RecordRef;
        Source: RecordRef;
    begin
        Setup.Open(Database::"Setup ori");
        if Setup.FindFirst() then
            if SetupExisted then
                RestoreFields(Setup, SavedSetup)
            else
                Setup.Delete(false);
        if FindSource(Source) then
            if SourceExisted then
                RestoreFields(Source, SavedSource)
            else
                Source.Delete(false);
    end;

    local procedure SaveFields(var RecRef: RecordRef; FieldNos: Text; var Saved: Dictionary of [Integer, Text])
    var
        FieldNoText: Text;
        FieldNo: Integer;
    begin
        foreach FieldNoText in FieldNos.Split(',') do begin
            Evaluate(FieldNo, FieldNoText);
            Saved.Add(FieldNo, Format(RecRef.Field(FieldNo).Value(), 0, 9));
        end;
    end;

    local procedure RestoreFields(var RecRef: RecordRef; Saved: Dictionary of [Integer, Text])
    var
        FieldNo: Integer;
        DateTimeValue: DateTime;
        BooleanValue: Boolean;
    begin
        foreach FieldNo in Saved.Keys() do
            if RecRef.Field(FieldNo).Type() = FieldType::Boolean then begin
                Evaluate(BooleanValue, Saved.Get(FieldNo), 9);
                RecRef.Field(FieldNo).Value(BooleanValue);
            end else begin
                DateTimeValue := 0DT;
                if Saved.Get(FieldNo) <> '' then
                    Evaluate(DateTimeValue, Saved.Get(FieldNo), 9);
                RecRef.Field(FieldNo).Value(DateTimeValue);
            end;
        RecRef.Modify(false);
    end;

    /// <summary>True when the company window is open or the source row still has its setup flag. Proves the restore.</summary>
    /// <returns>True when a request left setup mode on.</returns>
    procedure IsLeftOn(): Boolean
    var
        Setup: RecordRef;
        Source: RecordRef;
        IsOn: Boolean;
    begin
        Setup.Open(Database::"Setup ori");
        if Setup.FindFirst() then begin
            IsOn := Setup.Field(39).Value();
            if IsOn then
                exit(true);
        end;
        if FindSource(Source) then
            IsOn := Source.Field(8).Value();
        exit(IsOn);
    end;
}
