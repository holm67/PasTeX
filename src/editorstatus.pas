unit EditorStatus;
{ SPDX-License-Identifier: GPL-3.0-or-later }
{$mode objfpc}{$H+}{$codepage utf8}
interface
uses Classes, TeXDocument, MathModel;
type
  TEditorStatusCache=class
  private
    FParts:TStringList;
    FDocument:TTeXDocument;
    FRevision,FNextWord:Integer;
    FPreambleOnly:Boolean;
    FWords:SizeInt;
    FMetrics:array of record Breaks,LastColumn,Line,Column:Integer; Words:SizeInt; end;
  public
    constructor Create;
    destructor Destroy; override;
    procedure Refresh(Document:TTeXDocument; Revision:Integer; Deadline:QWord=0);
    function WordsReady:Boolean;
    procedure Position(Block,Offset:Integer; out Line,Column:Integer);
    property Words:SizeInt read FWords;
  end;
function CommandPath(Node:TMathNode):string;
implementation
uses SysUtils, Types, Math, SourceRanges, LazUTF8, TeXMacros, DocumentInfo;
function CommandPath(Node:TMathNode):string;
var Name,Code:string; P:Integer;
begin
  Result:='';
  while Node<>nil do begin
    Name:=''; Code:=Node.Prefix;
    if Node.Kind in [mkEnvironment,mkVerbatim] then Name:='\begin{'+Node.Text+'}'
    else if (Node.Kind=mkFormula) and (Pos('\begin{',Code)<>1) then begin
      if Code='$' then Name:='$…$' else if Code='$$' then Name:='$$…$$'
      else if Code='\[' then Name:='\[…\]' else if Code='\(' then Name:='\(…\)';
    end else if Node.Kind in [mkFraction,mkRoot,mkIndexedRoot] then begin
      if Node is TInfixFraction then Name:=Node.Text
      else if Node.Kind=mkFraction then Name:='\frac' else Name:='\sqrt';
    end;
    if (Name='') and not (Node.Kind in [mkRow,mkProse,mkText,mkRaw]) and not (Node.Parent is TInfixFraction) then begin
      if Code='' then Code:=Node.Text;
      if (Code='') and (Node.Kind in [mkDefinition,mkUnknownCommand,mkDiagram]) then Code:=Node.TeX;
      P:=1;
      if Copy(Code,1,1)='\' then begin
        Name:='\'+ReadTeXCommand(Code,P);
        if Name='\begin' then Name:=Name+'{'+ReadTeXGroup(Code,P,'{','}')+'}';
      end else if (Copy(Code,1,1)='^') or (Copy(Code,1,1)='_') then Name:=Code[1];
    end;
    if Name<>'' then begin if Result<>'' then Result:=Name+string(' › ')+Result else Result:=Name; end;
    Node:=Node.Parent;
  end;
end;
procedure Measure(const Text:string; Offset:Integer; out Breaks,LastColumn:Integer);
var P:TPoint;
begin
  Offset:=EnsureRange(Offset,0,Length(Text));
  if (Offset>0) and (Offset<Length(Text)) and (Text[Offset]=#13) and (Text[Offset+1]=#10) then Dec(Offset);
  P:=SourceBytePoint(Text,Offset); Breaks:=P.Y-1;
  LastColumn:=UTF8Length(PChar(Text)+Offset-(P.X-1),P.X-1);
end;
constructor TEditorStatusCache.Create;
begin inherited Create; FParts:=TStringList.Create; FRevision:=-1; end;
destructor TEditorStatusCache.Destroy;
begin FParts.Free; inherited Destroy; end;
function TEditorStatusCache.WordsReady:Boolean;
begin Result:=FNextWord>=FParts.Count; end;
procedure TEditorStatusCache.Refresh(Document:TTeXDocument; Revision:Integer; Deadline:QWord);
var I,N,Line,Column:Integer; Text:string;
begin
  if (Document<>FDocument) or (Revision<>FRevision) then begin
    FDocument:=Document; FRevision:=Revision; FWords:=0; N:=Document.Blocks.Count+1;
    while FParts.Count>N do FParts.Delete(FParts.Count-1);
    SetLength(FMetrics,N); Line:=1; Column:=1; FNextWord:=N;
    for I:=0 to N-1 do begin
      if I=0 then Text:=Document.Preamble else Text:=Document.Blocks[I-1];
      if (I>=FParts.Count) or (FParts[I]<>Text) or (Document.PreambleOnly<>FPreambleOnly) then begin
        Measure(Text,Length(Text),FMetrics[I].Breaks,FMetrics[I].LastColumn);
        if (I=0) or Document.PreambleOnly then FMetrics[I].Words:=0 else FMetrics[I].Words:=-1;
        if I>=FParts.Count then FParts.Add(Text) else FParts[I]:=Text;
      end;
      FMetrics[I].Line:=Line; FMetrics[I].Column:=Column;
      Inc(Line,FMetrics[I].Breaks);
      if FMetrics[I].Breaks>0 then Column:=FMetrics[I].LastColumn+1 else Inc(Column,FMetrics[I].LastColumn);
      if FMetrics[I].Words<0 then FNextWord:=Min(FNextWord,I) else Inc(FWords,FMetrics[I].Words);
    end;
    FPreambleOnly:=Document.PreambleOnly;
  end;
  { Positions are ready immediately. Resume the word estimate between input events. }
  while not WordsReady do begin
    I:=FNextWord; Inc(FNextWord);
    if FMetrics[I].Words>=0 then Continue;
    FMetrics[I].Words:=DocumentStatistics('',FParts[I]).Words;
    Inc(FWords,FMetrics[I].Words);
    if (Deadline<>0) and (GetTickCount64>=Deadline) then Exit;
  end;
end;
procedure TEditorStatusCache.Position(Block,Offset:Integer; out Line,Column:Integer);
var I,Breaks,LastColumn:Integer;
begin
  Line:=1; Column:=1; I:=Block+1; if (I<0) or (I>=FParts.Count) then Exit;
  Measure(FParts[I],Offset,Breaks,LastColumn); Line:=FMetrics[I].Line+Breaks;
  Column:=LastColumn+1; if Breaks=0 then Column:=FMetrics[I].Column+LastColumn;
end;
end.
