namespace Origo.Bifrost.Manufacturing.Test;

using Microsoft.Finance.GeneralLedger.Ledger;
using Microsoft.Inventory.Ledger;
using Microsoft.Inventory.Setup;
using Microsoft.Manufacturing.Capacity;
using System.TestLibraries.Utilities;

/// <summary>Proves that a fixture cleanup removes the registers its entries name and no other register (issue 98).</summary>
codeunit 97694 "Mfg Register Test Lib ori"
{
    var
        Assert: Codeunit "Library Assert";
        ItemRegisterNos: List of [Integer];
        GLRegisterNos: List of [Integer];
        UnrelatedItemRegisterNo: Integer;
        UnrelatedGLRegisterNo: Integer;
        SavedAutomaticCostPosting: Boolean;
        FixturePrefix: Code[10];

    /// <summary>Cost posting creates G/L registers. Call before the fixture posts.</summary>
    procedure EnableAutomaticCostPosting()
    var
        Setup: Record "Inventory Setup";
    begin
        Setup.Get();
        SavedAutomaticCostPosting := Setup."Automatic Cost Posting";
        Setup."Automatic Cost Posting" := true;
        Setup.Modify(false);
    end;

    /// <summary>Records the fixture's own register numbers, then adds registers that lie inside its entry ranges but that no entry names.</summary>
    procedure PlantUnrelatedRegisters(Prefix: Code[10])
    var
        ItemEntry: Record "Item Ledger Entry";
        ValueEntry: Record "Value Entry";
        CapacityEntry: Record "Capacity Ledger Entry";
        Relation: Record "G/L - Item Ledger Relation";
        ItemRegister: Record "Item Register";
    begin
        Clear(ItemRegisterNos);
        Clear(GLRegisterNos);
        Clear(UnrelatedGLRegisterNo);
        FixturePrefix := Prefix;
        ItemEntry.SetFilter("Item No.", '%1|%2', Prefix + '-C', Prefix + '-P');
        if ItemEntry.FindSet() then
            repeat
                AddNo(ItemRegisterNos, ItemEntry."Item Register No.");
            until ItemEntry.Next() = 0;
        ValueEntry.SetFilter("Item No.", '%1|%2|%3', Prefix + '-C', Prefix + '-P', '');
        if ValueEntry.FindSet() then
            repeat
                if (ValueEntry."Item No." <> '') or (ValueEntry."Order No." = Prefix) then begin
                    AddNo(ItemRegisterNos, ValueEntry."Item Register No.");
                    Relation.SetRange("Value Entry No.", ValueEntry."Entry No.");
                    if Relation.FindSet() then
                        repeat
                            AddNo(GLRegisterNos, Relation."G/L Register No.");
                        until Relation.Next() = 0;
                end;
            until ValueEntry.Next() = 0;
        CapacityEntry.SetRange("Order No.", Prefix);
        if CapacityEntry.FindSet() then
            repeat
                AddNo(ItemRegisterNos, CapacityEntry."Item Register No.");
            until CapacityEntry.Next() = 0;
        Assert.AreNotEqual(0, ItemRegisterNos.Count(), 'The fixture must own an item register before cleanup.');

        if ItemRegister.FindLast() then
            UnrelatedItemRegisterNo := ItemRegister."No." + 1000;
        ItemRegister.Init();
        ItemRegister."No." := UnrelatedItemRegisterNo;
        if ItemEntry.FindFirst() then begin
            ItemRegister."From Entry No." := ItemEntry."Entry No.";
            ItemRegister."To Entry No." := ItemEntry."Entry No.";
        end else begin
            // A capacity-only register: no item entries, only the capacity range.
            CapacityEntry.FindFirst();
            ItemRegister."From Capacity Entry No." := CapacityEntry."Entry No.";
            ItemRegister."To Capacity Entry No." := CapacityEntry."Entry No.";
        end;
        ItemRegister.Insert(false);
        PlantUnrelatedGLRegister();
    end;

    /// <summary>Removes the planted registers, restores setup and commits before asserting, so a failure leaves nothing behind.</summary>
    procedure AssertOnlyOwnRegistersRemoved()
    var
        ItemRegister: Record "Item Register";
        GLRegister: Record "G/L Register";
        Setup: Record "Inventory Setup";
        ValueEntry: Record "Value Entry";
        CapacityEntry: Record "Capacity Ledger Entry";
        RegisterNo: Integer;
        EntriesLeft: Integer;
        OwnItemLeft: Integer;
        OwnGLLeft: Integer;
        ItemKept: Boolean;
        GLKept: Boolean;
    begin
        foreach RegisterNo in ItemRegisterNos do
            if ItemRegister.Get(RegisterNo) then
                OwnItemLeft += 1;
        foreach RegisterNo in GLRegisterNos do
            if GLRegister.Get(RegisterNo) then
                OwnGLLeft += 1;
        ValueEntry.SetRange("Order No.", FixturePrefix);
        CapacityEntry.SetRange("Order No.", FixturePrefix);
        EntriesLeft := ValueEntry.Count() + CapacityEntry.Count();
        ItemKept := ItemRegister.Get(UnrelatedItemRegisterNo);
        if ItemKept then
            ItemRegister.Delete(false);
        GLKept := (UnrelatedGLRegisterNo = 0) or GLRegister.Get(UnrelatedGLRegisterNo);
        if (UnrelatedGLRegisterNo <> 0) and GLKept then
            GLRegister.Delete(false);
        Setup.Get();
        Setup."Automatic Cost Posting" := SavedAutomaticCostPosting;
        Setup.Modify(false);
        Commit();

        Assert.IsTrue(ItemKept, 'The unrelated item register must survive the cleanup.');
        Assert.IsTrue(GLKept, 'The unrelated G/L register must survive the cleanup.');
        Assert.AreEqual(0, EntriesLeft, 'No value or capacity entry of the fixture order may remain.');
        Assert.AreEqual(0, OwnItemLeft, 'Every item register of the fixture must be removed.');
        Assert.AreEqual(0, OwnGLLeft, 'Every G/L register of the fixture must be removed.');
    end;

    /// <summary>Asserts that cost posting gave the fixture at least one G/L register of its own.</summary>
    procedure AssertOwnsGLRegister()
    begin
        Assert.AreNotEqual(0, GLRegisterNos.Count(), 'The fixture must own a G/L register before cleanup.');
    end;

    local procedure PlantUnrelatedGLRegister()
    var
        Relation: Record "G/L - Item Ledger Relation";
        GLRegister: Record "G/L Register";
        Source: Record "G/L Register";
        RegisterNo: Integer;
    begin
        if GLRegisterNos.Count() = 0 then
            exit;
        GLRegisterNos.Get(1, RegisterNo);
        Source.Get(RegisterNo);
        Relation.SetRange("G/L Register No.", RegisterNo);
        Assert.IsFalse(Relation.IsEmpty(), 'The fixture G/L register must be linked to an item ledger entry.');
        GLRegister.FindLast();
        UnrelatedGLRegisterNo := GLRegister."No." + 1000;
        GLRegister.Init();
        GLRegister."No." := UnrelatedGLRegisterNo;
        GLRegister."From Entry No." := Source."From Entry No.";
        GLRegister."To Entry No." := Source."From Entry No.";
        GLRegister.Insert(false);
    end;

    local procedure AddNo(var Numbers: List of [Integer]; Number: Integer)
    begin
        if (Number <> 0) and not Numbers.Contains(Number) then
            Numbers.Add(Number);
    end;
}
