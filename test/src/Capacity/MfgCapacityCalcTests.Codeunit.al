namespace Origo.Bifrost.Manufacturing.Test;

using Microsoft.Manufacturing.Capacity;
using Microsoft.Manufacturing.MachineCenter;
using Microsoft.Manufacturing.WorkCenter;
using Origo.Bifrost;
using System.TestLibraries.Security.AccessControl;
using System.TestLibraries.Utilities;

/// <summary>Issue 70 Calculate: rebuild twice gives the same entries, absences keep user-entered fields, refusals, languages, restricted roles.</summary>
codeunit 97677 "Mfg Capacity Calc Tests ori"
{
    Subtype = Test;
    TestPermissions = Disabled;

    var
        Fixture: Codeunit "Mfg Capacity Test Lib ori";
        LogFixture: Codeunit "Mfg Reopen Fixture ori";
        Data: Codeunit "Mfg Test Data ori";
        Assert: Codeunit "Library Assert";
        PrefixTok: Label 'X30CAPT', Locked = true;

    [Test]
    procedure AC01_WorkCenterTwiceSameEntriesAbsencesKept()
    begin
        CheckTwice(false);
    end;

    [Test]
    procedure AC01_MachineCenterTwiceSameEntriesAbsencesKept()
    begin
        CheckTwice(true);
    end;

    local procedure CheckTwice(IsMachine: Boolean)
    var
        Response: JsonObject;
        Request: JsonObject;
        Languages: List of [Integer];
        LanguageId: Integer;
        AbsenceBefore: Text;
        OutsideBefore: Text;
        CalendarOutsideBefore: Text;
        CalendarFirst: Text;
        Unit: Text;
        Entries: Integer;
        Capacity: Decimal;
    begin
        Fixture.Seed(PrefixTok, IsMachine);
        DeleteAbsences();
        Request := Calculate(IsMachine, WorkDate(), WorkDate() + 3);
        AddAbsences(IsMachine);
        AbsenceBefore := AbsenceFields(IsMachine, WorkDate(), WorkDate() + 3);
        OutsideBefore := AbsenceFull(IsMachine, WorkDate() - 20, WorkDate() - 20);
        CalendarOutsideBefore := CalendarFull(IsMachine, WorkDate() + 4, WorkDate() + 30) + CalendarFull(IsMachine, WorkDate() - 30, WorkDate() - 1);
        Languages.Add(1033);
        Languages.Add(1039);
        foreach LanguageId in Languages do begin
            Response := Data.Invoke("Message Type ori"::"Manufacturing.CapacityCalendar.Calculate", Request, LanguageId, false);
            Assert.AreEqual('Success', Data.TextValue(Response, 'status'), 'Calculate succeeds.');
            Entries := CountEntries(IsMachine, WorkDate(), WorkDate() + 3);
            Assert.IsTrue(Entries > 0, 'Calendar entries exist after calculation.');
            Assert.AreEqual(Entries, Data.NumberValue(Response, 'entriesCreated'), 'Entry count in response.');
            Assert.AreEqual(SumCapacity(IsMachine, WorkDate(), WorkDate() + 3), Data.NumberValue(Response, 'totalCapacity'), 'Total capacity in response.');
            Unit := Data.TextValue(Response, 'capacityUnitOfMeasure');
            Assert.AreEqual(PrefixTok, Unit, 'Capacity unit.');
            if CalendarFirst = '' then
                CalendarFirst := CalendarKeys(IsMachine, WorkDate(), WorkDate() + 3)
            else
                Assert.AreEqual(CalendarFirst, CalendarKeys(IsMachine, WorkDate(), WorkDate() + 3), 'Second calculation gives the same calendar entries.');
            Assert.AreEqual(AbsenceBefore, AbsenceFields(IsMachine, WorkDate(), WorkDate() + 3), 'User-entered absence fields are unchanged.');
            Assert.IsTrue(AllUpdated(IsMachine, WorkDate(), WorkDate() + 3), 'Native calculation re-applies absences in scope.');
            Assert.AreEqual(OutsideBefore, AbsenceFull(IsMachine, WorkDate() - 20, WorkDate() - 20), 'Out-of-scope absence is untouched.');
            Assert.AreEqual(CalendarOutsideBefore, CalendarFull(IsMachine, WorkDate() + 4, WorkDate() + 30) + CalendarFull(IsMachine, WorkDate() - 30, WorkDate() - 1), 'Out-of-scope calendar entries are untouched.');
            Capacity := SumCapacity(IsMachine, WorkDate(), WorkDate() + 3);
            Assert.IsTrue(Capacity >= 0, 'Capacity is computed.');
        end;
        DeleteAbsences();
        Fixture.Cleanup(PrefixTok);
    end;

    local procedure DeleteAbsences()
    var
        Absence: Record "Calendar Absence Entry";
    begin
        Absence.SetRange(Description, 'X70 absence');
        Absence.DeleteAll();
    end;

    [Test]
    procedure AC04_Refusals()
    var
        Center: Record "Work Center";
        Other: Record "Work Center";
        Request: JsonObject;
    begin
        Fixture.Seed(PrefixTok, false);
        Refuse(Calculate(false, WorkDate() + 3, WorkDate()), 'InvalidParameterFormat');
        Request := Calculate(false, WorkDate(), WorkDate() + 1);
        Request.Add('extra', 'x');
        Refuse(Request, 'UnknownParameter');
        Request := Calculate(false, WorkDate(), WorkDate() + 1);
        Request.Replace('no', 'X30NOPE');
        Refuse(Request, 'RecordNotFound');
        Request := Calculate(false, WorkDate(), WorkDate() + 1);
        Request.Remove('no');
        Refuse(Request, 'MissingParameter');
        Request := Calculate(false, WorkDate(), WorkDate() + 1);
        Request.Remove('endingDate');
        Refuse(Request, 'MissingParameter');
        Request := Calculate(false, WorkDate(), WorkDate() + 1);
        Request.Replace('startingDate', '2026-13-45');
        Refuse(Request, 'InvalidParameterFormat');
        Request := Calculate(false, WorkDate(), WorkDate() + 1);
        Request.Replace('type', 'bogus');
        Refuse(Request, 'InvalidParameterFormat');
        Other."No." := 'X30CAP2';
        Other.Insert();
        Request := Calculate(false, WorkDate(), WorkDate() + 1);
        Request.Add('systemId', Format(Other.SystemId, 0, 4));
        Refuse(Request, 'ConflictingIdentifiers');
        Other.Delete();
        Center.Get(PrefixTok);
        Center."Shop Calendar Code" := '';
        Center.Modify();
        Refuse(Calculate(false, WorkDate(), WorkDate() + 1), 'PreconditionFailed');
        Center."Shop Calendar Code" := PrefixTok;
        Center.Blocked := true;
        Center.Modify();
        Refuse(Calculate(false, WorkDate(), WorkDate() + 1), 'PreconditionFailed');
        Fixture.Cleanup(PrefixTok);
    end;

    [Test]
    procedure AC05_ReadRoleDeniedMfgRoleAllowed()
    var
        LowerPermissions: Codeunit "Library - Lower Permissions";
        Response: JsonObject;
        MessageId: Guid;
        Languages: List of [Integer];
        LanguageId: Integer;
        Pass: Integer;
        Before: Text;
        Raw: Text;
    begin
        Fixture.Seed(PrefixTok, false);
        Languages.Add(1033);
        Languages.Add(1039);
        Before := CalendarFull(false, WorkDate() - 30, WorkDate() + 30);
        for Pass := 1 to 2 do
            foreach LanguageId in Languages do begin
                LowerPermissions.SetExactPermissionSet('BIFROST API ori');
                LowerPermissions.AddPermissionSet('D365 BASIC');
                LowerPermissions.AddPermissionSet('D365 READ');
                LowerPermissions.AddPermissionSet('Mfg Cap NoGrant ori');
                if Pass = 1 then
                    LowerPermissions.AddPermissionSet('BIFROST Read ori')
                else
                    begin
                        LowerPermissions.AddPermissionSet('BIFROST Mfg ori');
                    end;
                Response := Data.Invoke("Message Type ori"::"Manufacturing.CapacityCalendar.Calculate", Calculate(false, WorkDate(), WorkDate() + 1), LanguageId, false, MessageId);
                LowerPermissions.SetOutsideO365Scope();
                if Pass = 1 then begin
                    Data.AssertRefusal(Response, 'PermissionDenied');
                    LogFixture.AssertLoggedError(MessageId, 'PermissionDenied');
                    Assert.AreEqual(Before, CalendarFull(false, WorkDate() - 30, WorkDate() + 30), 'Denied call changes no calendar entry.');
                end else begin
                    Response.WriteTo(Raw);
                    Assert.AreEqual('Success', Data.TextValue(Response, 'status'), 'Write role calculates under restricted permissions. ' + Raw);
                end;
            end;
        Fixture.Cleanup(PrefixTok);
    end;

    [Test]
    procedure C2_HelpEnglishAndDiscoveryLocalized()
    var
        Contract: Interface "Msg Contract ori";
        Discovery: Interface "Msg Discovery ori";
        Kind: Enum "Message Type ori";
        Notes: Text;
        English: Text;
        Description: Text;
        PreviousLanguage: Integer;
    begin
        Kind := Kind::"Manufacturing.CapacityCalendar.Calculate";
        Contract := Kind;
        Discovery := Kind;
        PreviousLanguage := GlobalLanguage();
        GlobalLanguage(1033);
        Contract.GetNotes(Notes);
        English := Notes;
        Description := Discovery.GetSelectionDescription();
        GlobalLanguage(1039);
        Contract.GetNotes(Notes);
        Assert.AreEqual(English, Notes, 'Help is English in every language.');
        Assert.AreNotEqual(Description, Discovery.GetSelectionDescription(), 'Catalogue text is translated.');
        Assert.IsTrue(English.Contains('re-applies absences'), 'Help names the absence re-application.');
        Assert.IsFalse(LowerCase(English).Contains('message type'), 'Help avoids the phrase message type.');
        GlobalLanguage(PreviousLanguage);
    end;

    local procedure Calculate(IsMachine: Boolean; StartingDate: Date; EndingDate: Date) Result: JsonObject
    begin
        if IsMachine then begin
            Result.Add('type', 'machineCenter');
            Result.Add('no', PrefixTok + '-M');
        end else begin
            Result.Add('type', 'workCenter');
            Result.Add('no', PrefixTok);
        end;
        Result.Add('startingDate', Format(StartingDate, 0, 9));
        Result.Add('endingDate', Format(EndingDate, 0, 9));
    end;

    local procedure Refuse(Request: JsonObject; ExpectedCode: Text)
    var
        Entry: Record "Calendar Entry";
        Before: Integer;
        Languages: List of [Integer];
        LanguageId: Integer;
        MessageId: Guid;
        Response: JsonObject;
    begin
        Before := Entry.Count();
        Languages.Add(1033);
        Languages.Add(1039);
        foreach LanguageId in Languages do begin
            Response := Data.Invoke("Message Type ori"::"Manufacturing.CapacityCalendar.Calculate", Request, LanguageId, false, MessageId);
            Data.AssertRefusal(Response, ExpectedCode);
            LogFixture.AssertLoggedError(MessageId, ExpectedCode);
            Assert.AreEqual(Before, Entry.Count(), 'Refusal changes no calendar entry.');
        end;
    end;

    local procedure AddAbsences(IsMachine: Boolean)
    begin
        InsertAbsence(IsMachine, WorkDate() + 1, 090000T, 100000T, true);
        InsertAbsence(IsMachine, WorkDate() + 2, 090000T, 100000T, false);
        InsertAbsence(IsMachine, WorkDate() - 20, 090000T, 100000T, true);
    end;

    local procedure InsertAbsence(IsMachine: Boolean; AbsenceDate: Date; FromTime: Time; ToTime: Time; IsUpdated: Boolean)
    var
        Absence: Record "Calendar Absence Entry";
    begin
        if IsMachine then begin
            Absence."Capacity Type" := Absence."Capacity Type"::"Machine Center";
            Absence."No." := PrefixTok + '-M';
        end else begin
            Absence."Capacity Type" := Absence."Capacity Type"::"Work Center";
            Absence."No." := PrefixTok;
        end;
        Absence.Date := AbsenceDate;
        Absence."Starting Time" := FromTime;
        Absence."Ending Time" := ToTime;
        Absence."Work Center No." := PrefixTok;
        Absence.Capacity := 1;
        Absence.Description := 'X70 absence';
        Absence.Updated := IsUpdated;
        Absence.Insert();
    end;

    local procedure ApplyAbsenceFilter(var Absence: Record "Calendar Absence Entry"; IsMachine: Boolean; FromDate: Date; ToDate: Date)
    begin
        if IsMachine then
            Absence.SetRange("Capacity Type", Absence."Capacity Type"::"Machine Center")
        else
            Absence.SetRange("Capacity Type", Absence."Capacity Type"::"Work Center");
        if IsMachine then
            Absence.SetRange("No.", PrefixTok + '-M')
        else
            Absence.SetRange("No.", PrefixTok);
        Absence.SetRange(Date, FromDate, ToDate);
    end;

    local procedure AbsenceFields(IsMachine: Boolean; FromDate: Date; ToDate: Date) Result: Text
    var
        Absence: Record "Calendar Absence Entry";
    begin
        ApplyAbsenceFilter(Absence, IsMachine, FromDate, ToDate);
        if Absence.FindSet() then
            repeat
                Result += StrSubstNo('%1|%2|%3|%4|%5|%6|%7|%8;', Absence."Capacity Type", Absence."No.", Absence.Date, Absence."Starting Time", Absence."Ending Time", Absence."Work Center No.", Absence.Capacity, Absence.Description);
            until Absence.Next() = 0;
    end;

    local procedure AbsenceFull(IsMachine: Boolean; FromDate: Date; ToDate: Date) Result: Text
    var
        Absence: Record "Calendar Absence Entry";
    begin
        ApplyAbsenceFilter(Absence, IsMachine, FromDate, ToDate);
        if Absence.FindSet() then
            repeat
                Result += StrSubstNo('%1|%2|%3|%4|%5;', AbsenceFields(IsMachine, Absence.Date, Absence.Date), Absence.Updated, Absence.SystemModifiedAt, Absence.SystemModifiedBy, Absence.SystemId);
            until Absence.Next() = 0;
    end;

    local procedure AllUpdated(IsMachine: Boolean; FromDate: Date; ToDate: Date): Boolean
    var
        Absence: Record "Calendar Absence Entry";
    begin
        ApplyAbsenceFilter(Absence, IsMachine, FromDate, ToDate);
        Absence.SetRange(Updated, false);
        exit(Absence.IsEmpty());
    end;

    local procedure ApplyCalendarFilter(var Entry: Record "Calendar Entry"; IsMachine: Boolean; FromDate: Date; ToDate: Date)
    begin
        if IsMachine then begin
            Entry.SetRange("Capacity Type", Entry."Capacity Type"::"Machine Center");
            Entry.SetRange("No.", PrefixTok + '-M');
        end else begin
            Entry.SetRange("Capacity Type", Entry."Capacity Type"::"Work Center");
            Entry.SetRange("No.", PrefixTok);
        end;
        Entry.SetRange(Date, FromDate, ToDate);
    end;

    local procedure CountEntries(IsMachine: Boolean; FromDate: Date; ToDate: Date): Integer
    var
        Entry: Record "Calendar Entry";
    begin
        ApplyCalendarFilter(Entry, IsMachine, FromDate, ToDate);
        exit(Entry.Count());
    end;

    local procedure SumCapacity(IsMachine: Boolean; FromDate: Date; ToDate: Date): Decimal
    var
        Entry: Record "Calendar Entry";
    begin
        ApplyCalendarFilter(Entry, IsMachine, FromDate, ToDate);
        Entry.CalcSums("Capacity (Effective)");
        exit(Entry."Capacity (Effective)");
    end;

    local procedure CalendarKeys(IsMachine: Boolean; FromDate: Date; ToDate: Date) Result: Text
    var
        Entry: Record "Calendar Entry";
    begin
        ApplyCalendarFilter(Entry, IsMachine, FromDate, ToDate);
        if Entry.FindSet() then
            repeat
                Result += StrSubstNo('%1|%2|%3|%4|%5|%6|%7|%8|%9;', Entry."Capacity Type", Entry."No.", Entry.Date, Entry."Work Shift Code", Entry."Starting Time", Entry."Ending Time", Entry."Capacity (Total)", Entry."Capacity (Effective)", Entry."Absence Capacity");
            until Entry.Next() = 0;
    end;

    local procedure CalendarFull(IsMachine: Boolean; FromDate: Date; ToDate: Date) Result: Text
    var
        Entry: Record "Calendar Entry";
    begin
        ApplyCalendarFilter(Entry, IsMachine, FromDate, ToDate);
        if Entry.FindSet() then
            repeat
                Result += StrSubstNo('%1|%2|%3;', CalendarKeys(IsMachine, Entry.Date, Entry.Date), Entry.SystemId, Entry.SystemModifiedAt);
            until Entry.Next() = 0;
    end;
}
