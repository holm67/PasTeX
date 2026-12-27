unit TeXPreambleCommands;
{ SPDX-License-Identifier: GPL-3.0-or-later }
{$mode objfpc}{$H+}
interface
uses Classes, Contnrs;
type
  TPreambleCommand=class
    Start,Finish:Integer;
    Argument,Options:string;
    HasOptions:Boolean;
    function Source(const Command:string):string;
  end;
procedure PreambleCommands(const Source,Command:string; Dest:TObjectList);
function ReplacePreambleCommands(const Source,Command,Replacement:string):string;
implementation
uses TeXMacros, SourceRanges;
function TPreambleCommand.Source(const Command:string):string;
begin
  Result:='\'+Command; if HasOptions then Result:=Result+'['+Options+']'; Result:=Result+'{'+Argument+'}';
end;
procedure CollectCommands(const Source,Command:string; Dest:TObjectList; out DocumentStart:Integer);
var P:Integer; Entry:TTeXPreambleItem; Item:TPreambleCommand;
begin
  Dest.Clear; P:=1; DocumentStart:=Length(Source)+1;
  while NextPreambleItem(Source,P,Entry) do begin
    if Entry.Name='begin' then begin DocumentStart:=Entry.Start; Exit; end;
    if (Entry.Name<>Command) or not Entry.Complete then Continue;
    Item:=TPreambleCommand.Create; Item.Start:=Entry.Start; Item.Finish:=P;
    Item.HasOptions:=Entry.HasOptions; Item.Options:=Entry.Options;
    Item.Argument:=Entry.Argument; Dest.Add(Item);
  end;
end;
procedure PreambleCommands(const Source,Command:string; Dest:TObjectList);
var DocumentStart:Integer;
begin CollectCommands(Source,Command,Dest,DocumentStart); end;
function ReplacePreambleCommands(const Source,Command,Replacement:string):string;
var Items:TObjectList; Item:TPreambleCommand; I,P,InsertAt:Integer;
begin
  Items:=TObjectList.Create(True);
  try
    CollectCommands(Source,Command,Items,InsertAt); Result:=''; P:=1;
    if Items.Count=0 then begin Result:=Source; InsertSourceLines(Result,InsertAt,Replacement); Exit; end;
    for I:=0 to Items.Count-1 do begin
      Item:=TPreambleCommand(Items[I]); Result:=Result+Copy(Source,P,Item.Start-P);
      if I=0 then Result:=Result+Replacement; P:=Item.Finish;
    end;
    Result:=Result+Copy(Source,P,MaxInt);
  finally Items.Free; end;
end;
end.
