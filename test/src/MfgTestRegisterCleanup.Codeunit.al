namespace Origo.Bifrost.Manufacturing.Test;

using Microsoft.Finance.GeneralLedger.Ledger;
using Microsoft.Inventory.Ledger;
using Microsoft.Manufacturing.Capacity;

/// <summary>Removes the item and G/L registers that a fixture's own ledger entries name. A register number range is never used.</summary>
codeunit 97693 "Mfg Test Register Cleanup ori"
{
    var
        FixturePrefix: Code[10];

    /// <summary>Call before any fixture entry or G/L - item ledger relation is deleted. A register that a foreign entry also names is kept.</summary>
    procedure DeleteOwnedRegisters(Prefix: Code[10])
    var
        ItemRegisterNos: List of [Integer];
        GLRegisterNos: List of [Integer];
        RegisterNo: Integer;
    begin
        FixturePrefix := Prefix;
        CollectFromItemEntries(ItemRegisterNos);
        CollectFromValueEntries(ItemRegisterNos, GLRegisterNos);
        CollectFromCapacityEntries(ItemRegisterNos);
        foreach RegisterNo in ItemRegisterNos do
            DeleteItemRegister(RegisterNo);
        foreach RegisterNo in GLRegisterNos do
            DeleteGLRegister(RegisterNo);
    end;

    /// <summary>
    /// Removes the capacity entries of the fixture's order and their value entries, which carry no item number.
    /// Left behind, they keep a register number that Business Central gives out again after the register is deleted.
    /// </summary>
    procedure DeleteOrderCapacityEntries(Prefix: Code[10])
    var
        ValueEntry: Record "Value Entry";
        Relation: Record "G/L - Item Ledger Relation";
        CapacityEntry: Record "Capacity Ledger Entry";
    begin
        ValueEntry.SetRange("Item No.", '');
        ValueEntry.SetRange("Order Type", ValueEntry."Order Type"::Production);
        ValueEntry.SetRange("Order No.", Prefix);
        if ValueEntry.FindSet() then
            repeat
                Relation.SetRange("Value Entry No.", ValueEntry."Entry No.");
                Relation.DeleteAll();
            until ValueEntry.Next() = 0;
        ValueEntry.DeleteAll();
        CapacityEntry.SetRange("Order Type", CapacityEntry."Order Type"::Production);
        CapacityEntry.SetRange("Order No.", Prefix);
        CapacityEntry.DeleteAll();
    end;

    local procedure CollectFromItemEntries(var ItemRegisterNos: List of [Integer])
    var
        ItemEntry: Record "Item Ledger Entry";
    begin
        ItemEntry.SetFilter("Item No.", '%1|%2', FixturePrefix + '-C', FixturePrefix + '-P');
        if ItemEntry.FindSet() then
            repeat
                AddNo(ItemRegisterNos, ItemEntry."Item Register No.");
            until ItemEntry.Next() = 0;
    end;

    local procedure CollectFromValueEntries(var ItemRegisterNos: List of [Integer]; var GLRegisterNos: List of [Integer])
    var
        ValueEntry: Record "Value Entry";
        Relation: Record "G/L - Item Ledger Relation";
    begin
        ValueEntry.SetFilter("Item No.", '%1|%2|%3', FixturePrefix + '-C', FixturePrefix + '-P', '');
        if ValueEntry.FindSet() then
            repeat
                if IsOwnValueEntry(ValueEntry) then begin
                    AddNo(ItemRegisterNos, ValueEntry."Item Register No.");
                    Relation.SetRange("Value Entry No.", ValueEntry."Entry No.");
                    if Relation.FindSet() then
                        repeat
                            AddNo(GLRegisterNos, Relation."G/L Register No.");
                        until Relation.Next() = 0;
                end;
            until ValueEntry.Next() = 0;
    end;

    local procedure CollectFromCapacityEntries(var ItemRegisterNos: List of [Integer])
    var
        CapacityEntry: Record "Capacity Ledger Entry";
    begin
        CapacityEntry.SetRange("Order No.", FixturePrefix);
        if CapacityEntry.FindSet() then
            repeat
                if IsOwnCapacityEntry(CapacityEntry) then
                    AddNo(ItemRegisterNos, CapacityEntry."Item Register No.");
            until CapacityEntry.Next() = 0;
        CapacityEntry.SetRange("Order No.", '');
        CapacityEntry.SetRange("Work Center No.", FixturePrefix);
        if CapacityEntry.FindSet() then
            repeat
                AddNo(ItemRegisterNos, CapacityEntry."Item Register No.");
            until CapacityEntry.Next() = 0;
    end;

    local procedure DeleteItemRegister(RegisterNo: Integer)
    var
        ItemRegister: Record "Item Register";
        ItemEntry: Record "Item Ledger Entry";
        ValueEntry: Record "Value Entry";
        CapacityEntry: Record "Capacity Ledger Entry";
    begin
        ItemEntry.SetRange("Item Register No.", RegisterNo);
        ItemEntry.SetFilter("Item No.", '<>%1&<>%2', FixturePrefix + '-C', FixturePrefix + '-P');
        if not ItemEntry.IsEmpty() then
            exit;
        ValueEntry.SetRange("Item Register No.", RegisterNo);
        if ValueEntry.FindSet() then
            repeat
                if not IsOwnValueEntry(ValueEntry) then
                    exit;
            until ValueEntry.Next() = 0;
        CapacityEntry.SetRange("Item Register No.", RegisterNo);
        if CapacityEntry.FindSet() then
            repeat
                if not IsOwnCapacityEntry(CapacityEntry) then
                    exit;
            until CapacityEntry.Next() = 0;
        if ItemRegister.Get(RegisterNo) then
            ItemRegister.Delete();
    end;

    local procedure DeleteGLRegister(RegisterNo: Integer)
    var
        GLRegister: Record "G/L Register";
        Relation: Record "G/L - Item Ledger Relation";
        ValueEntry: Record "Value Entry";
    begin
        Relation.SetRange("G/L Register No.", RegisterNo);
        if Relation.FindSet() then
            repeat
                if ValueEntry.Get(Relation."Value Entry No.") then
                    if not IsOwnValueEntry(ValueEntry) then
                        exit;
            until Relation.Next() = 0;
        if GLRegister.Get(RegisterNo) then
            GLRegister.Delete();
    end;

    local procedure IsOwnValueEntry(ValueEntry: Record "Value Entry"): Boolean
    var
        CapacityEntry: Record "Capacity Ledger Entry";
    begin
        if ValueEntry."Item No." in [FixturePrefix + '-C', FixturePrefix + '-P'] then
            exit(true);
        if ValueEntry."Item No." <> '' then
            exit(false);
        if ValueEntry."Order No." <> '' then
            exit((ValueEntry."Order Type" = ValueEntry."Order Type"::Production) and (ValueEntry."Order No." = FixturePrefix));
        if not CapacityEntry.Get(ValueEntry."Capacity Ledger Entry No.") then
            exit(false);
        exit(IsOwnCapacityEntry(CapacityEntry));
    end;

    local procedure IsOwnCapacityEntry(CapacityEntry: Record "Capacity Ledger Entry"): Boolean
    begin
        if CapacityEntry."Order No." = '' then
            exit(CapacityEntry."Work Center No." = FixturePrefix);
        exit((CapacityEntry."Order Type" = CapacityEntry."Order Type"::Production) and (CapacityEntry."Order No." = FixturePrefix));
    end;

    local procedure AddNo(var Numbers: List of [Integer]; Number: Integer)
    begin
        if (Number <> 0) and not Numbers.Contains(Number) then
            Numbers.Add(Number);
    end;
}
