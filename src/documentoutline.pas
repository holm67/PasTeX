unit DocumentOutline;
{ SPDX-License-Identifier: GPL-3.0-or-later }
{$mode objfpc}{$H+}
interface
uses Classes, SysUtils;
type
  TOutlineEntry=record Caption,Command,Target:string; BlockIndex,Offset,Group,Depth:Integer; end;
  TOutlineEntries=array of TOutlineEntry;
function DocumentOutlineEntries(Blocks:TStrings; const Preamble:string=''; const ActiveSource:string=''):TOutlineEntries;
implementation
uses TeXInputs, TeXMacros, TeXSectioning, TeXBibliography, TeXTables;
function DocumentOutlineEntries(Blocks:TStrings; const Preamble,ActiveSource:string):TOutlineEntries;
var I,P,A,Q,N,Group,ContentStart,Base:Integer; Source,Command,Caption,Target,Environment:string;
begin
  Result:=nil; N:=0; Base:=0; Environment:='';
  for I:=-1 to Blocks.Count-1 do begin
    if I<0 then Source:=Preamble else Source:=Blocks[I]; P:=1;
    while P<=Length(Source) do begin
      if Source[P]='%' then begin while (P<=Length(Source)) and (Source[P]<>#10) do Inc(P); Continue; end;
      if (Source[P]<>'\') or ((Base+P<=Length(ActiveSource)) and (ActiveSource[Base+P]<>'\')) then begin Inc(P); Continue; end;
      Q:=P; if ReadTeXDefinition(Source,Q) or SkipTeXLiteral(Source,Q) then begin P:=Q; Continue; end;
      A:=P-1; Command:=ReadTeXCommand(Source,P); Group:=-1; Caption:=''; Target:='';
      if (Command='begin') or (Command='end') then begin
        Target:=ReadTeXGroup(Source,P,'{','}');
        if FloatEnvironment(Target) or (Target='longtable') then
          if Command='end' then Environment:=''
          else if Pos('table',Target)>0 then Environment:='Table' else Environment:='Figure';
        Continue;
      end;
      if Copy(Source,P,1)='*' then Inc(P);
      if SectionIndex(Command)>=0 then Group:=0
      else if Command='caption' then Group:=1
      else if (Command='label') or (Command='tag') then Group:=2
      else if IsTeXInputCommand(Command) then Group:=3;
      if (Group<0) or ((I<0) and (Group<>3)) then Continue;
      if Group=3 then Target:=ReadTeXInput(Source,Command,P).Target
      else begin
        SkipTeXSpace(Source,P); if Copy(Source,P,1)='[' then ReadTeXGroup(Source,P,'[',']');
        SkipTeXSpace(Source,P); ContentStart:=P; Target:=ReadTeXGroup(Source,P,'{','}');
      end;
      if Group in [0,1] then begin
        Target:=ReferenceTitle(Target);
        Caption:=StringReplace(StringReplace(Target,'{','',[rfReplaceAll]),'}','',[rfReplaceAll]);
        if (Group=1) and (Environment<>'') then Caption:=Environment+': '+Caption;
      end else Caption:=Command+': '+Target;
      if N=Length(Result) then SetLength(Result,2*N+16);
      Result[N].Caption:=Caption; Result[N].Command:=Command; Result[N].Target:=Target;
      Result[N].BlockIndex:=I; Result[N].Offset:=A; Result[N].Group:=Group;
      Result[N].Depth:=SectionIndex(Command); Inc(N);
      { Labels inside captions and heading arguments still belong in the index. }
      if (Group in [0,1]) and (Copy(Source,ContentStart,1)='{') then P:=ContentStart+1;
    end;
    Inc(Base,Length(Source));
  end;
  SetLength(Result,N);
end;
end.
