unit PreambleModel;
{ SPDX-License-Identifier: GPL-3.0-or-later }
{$mode objfpc}{$H+}
interface
uses Classes, SysUtils, Contnrs;
type
  TPackageOption=class
    private FSlot:Integer;
    public Name,Options:string;
    constructor Create(const AName,AOptions:string);
  end;
  TPreambleModel=class
  private
    FSource:string;
    FSpans:array of record
      Start,Finish,Count:Integer;
      Command,Names,Options:string;
    end;
  public
    DocumentClassName,ClassOptions:string;
    Packages:TObjectList;
    constructor Create;
    destructor Destroy; override;
    procedure Load(const Source:string);
    function Source:string;
    function PackageIndex(const Name:string):Integer;
    procedure SetPackage(const Name,Options:string);
    procedure RemovePackage(const Name:string);
  end;
implementation
uses TeXMacros, SourceRanges;
constructor TPackageOption.Create(const AName,AOptions:string);
begin inherited Create; FSlot:=MaxInt; Name:=AName; Options:=AOptions; end;
constructor TPreambleModel.Create;
begin inherited Create; Packages:=TObjectList.Create(True); end;
destructor TPreambleModel.Destroy;
begin Packages.Free; inherited Destroy; end;
procedure TPreambleModel.Load(const Source:string);
var P,N,Q:Integer; Name,Names:string; Item:TTeXPreambleItem;
  procedure AddPackage(const Value:string);
  var Package:TPackageOption;
  begin
    Package:=TPackageOption.Create(Value,Item.Options); Package.FSlot:=N; Packages.Add(Package);
    if FSpans[N].Count>0 then FSpans[N].Names:=FSpans[N].Names+',';
    FSpans[N].Names:=FSpans[N].Names+Value;
    Inc(FSpans[N].Count);
  end;
begin
  FSource:=Source; Packages.Clear; FSpans:=nil; DocumentClassName:=''; ClassOptions:=''; P:=1;
  while NextPreambleItem(Source,P,Item) do begin
    if Item.Name='begin' then Break;
    if not Item.Complete or ((Item.Name<>'documentclass') and not IsPackageCommand(Item.Name)) then Continue;
    N:=Length(FSpans); SetLength(FSpans,N+1);
    FSpans[N].Start:=Item.Start; FSpans[N].Finish:=P; FSpans[N].Command:=Item.Name; FSpans[N].Options:=Item.Options;
    if Item.Name='documentclass' then begin
      DocumentClassName:=Trim(StripTeXComments(Item.Argument)); ClassOptions:=Item.Options; FSpans[N].Names:=DocumentClassName;
    end else begin
      Names:=StripTeXComments(Item.Argument); Q:=1;
      while Q<=Length(Names) do begin
        Name:=NextTeXListItem(Names,Q); if Name<>'' then AddPackage(Name);
      end;
      if FSpans[N].Count=0 then AddPackage('');
    end;
  end;
end;
function TPreambleModel.Source:string;
var I,J,P,K,First:Integer; Added,EOL,Names:string; Ordered,Unchanged,HadClass:Boolean;
  function Package(Index:Integer):TPackageOption;
  begin Result:=TPackageOption(Packages[Index]); end;
  function Declaration(const Command,Value,Options:string):string;
  begin
    Result:='\'+Command;
    if Trim(Options)<>'' then Result:=Result+'['+Options+']';
    Result:=Result+'{'+Value+'}';
  end;
begin
  { Keep packages at their original declarations across additions and deletions.
    An explicit reordering distributes them over the existing slots. }
  Ordered:=True;
  for I:=1 to Packages.Count-1 do if Package(I-1).FSlot>Package(I).FSlot then begin Ordered:=False; Break; end;
  Result:=''; P:=1; K:=0; HadClass:=False; EOL:=SourceLineBreak(FSource);
  for I:=0 to High(FSpans) do begin
    Result:=Result+Copy(FSource,P,FSpans[I].Start-P);
    if FSpans[I].Command='documentclass' then begin
      HadClass:=True;
      Unchanged:=(DocumentClassName=FSpans[I].Names) and (ClassOptions=FSpans[I].Options);
      if not Unchanged and (DocumentClassName<>'') then
        Result:=Result+Declaration('documentclass',DocumentClassName,ClassOptions);
    end else begin
      First:=K; Names:=''; Unchanged:=True;
      while K<Packages.Count do begin
        if Ordered then begin if Package(K).FSlot<>I then Break; end
        else if K-First=FSpans[I].Count then Break;
        if K>First then Names:=Names+',';
        Names:=Names+Package(K).Name;
        if Package(K).Options<>FSpans[I].Options then Unchanged:=False;
        Inc(K);
      end;
      Unchanged:=Unchanged and (K-First=FSpans[I].Count) and (Names=FSpans[I].Names);
      if not Unchanged then for J:=First to K-1 do begin
        if J>First then Result:=Result+EOL;
        Result:=Result+Declaration(FSpans[I].Command,Package(J).Name,Package(J).Options);
      end;
    end;
    P:=FSpans[I].Finish;
    if Unchanged then Result:=Result+Copy(FSource,FSpans[I].Start,P-FSpans[I].Start);
  end;
  Result:=Result+Copy(FSource,P,MaxInt);
  if not HadClass and (DocumentClassName<>'') then
    Result:=Declaration('documentclass',DocumentClassName,ClassOptions)+EOL+Result;
  if K>=Packages.Count then Exit;
  Added:='';
  for J:=K to Packages.Count-1 do Added:=Added+Declaration('usepackage',Package(J).Name,Package(J).Options)+EOL;
  InsertSourceLines(Result,PreambleInsertionPoint(Result),Added);
end;
function TPreambleModel.PackageIndex(const Name:string):Integer;
var I:Integer;
begin Result:=-1; for I:=0 to Packages.Count-1 do if TPackageOption(Packages[I]).Name=Name then Exit(I); end;
procedure TPreambleModel.SetPackage(const Name,Options:string);
var I:Integer;
begin I:=PackageIndex(Name); if I<0 then Packages.Add(TPackageOption.Create(Name,Options)) else TPackageOption(Packages[I]).Options:=Options; end;
procedure TPreambleModel.RemovePackage(const Name:string);
var I:Integer;
begin repeat I:=PackageIndex(Name); if I>=0 then Packages.Delete(I); until I<0; end;
end.
