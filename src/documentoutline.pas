unit DocumentOutline;
{ SPDX-License-Identifier: GPL-3.0-or-later }
{$mode objfpc}{$H+}
interface
uses Classes, SysUtils;
type
  TOutlineEntry=record Caption,Command,Target:string; BlockIndex,Offset,Group,Depth:Integer; end;
  TOutlineEntries=array of TOutlineEntry;
function DocumentOutlineEntries(Blocks:TStrings; const Preamble:string=''; const ActiveSource:string=''; BodyDelta:Integer=0):TOutlineEntries;
implementation
uses TeXInputs, TeXMacros, TeXSectioning, TeXBibliography, TeXTables;
function DocumentOutlineEntries(Blocks:TStrings; const Preamble,ActiveSource:string; BodyDelta:Integer):TOutlineEntries;
var I,P,A,N,Group,ContentStart,Base:Integer; Source,Command,Caption,Target,Environment:string;
    ShortVerbs:TSysCharSet;
begin
  Result:=nil; N:=0; Base:=0; Environment:=''; ShortVerbs:=ShortVerbDelimiters(Preamble);
  for I:=-1 to Blocks.Count-1 do begin
    if I<0 then Source:=Preamble else Source:=Blocks[I]; P:=1;
    while P<=Length(Source) do begin
      if (I>=0) and (Source[P] in ShortVerbs) and SkipShortVerb(Source,P) then Continue;
      if Source[P]='%' then begin P:=TeXLineEnd(Source,P); Continue; end;
      if (Source[P]<>'\') or (((I>=0) or (BodyDelta=0)) and (Base+P<=Length(ActiveSource)) and (ActiveSource[Base+P]<>'\')) then begin Inc(P); Continue; end;
      A:=P-1;
      if not ReadVisibleCommand(Source,P,Command) or SkipURLTarget(Source,Command,P) then Continue;
      Group:=-1; Caption:=''; Target:='';
      if (Command='begin') or (Command='end') then begin
        Target:=ReadTeXGroup(Source,P,'{','}');
        if FloatEnvironment(Target) or (Target='longtable') then
          if Command='end' then Environment:=''
          else if Pos('table',Target)>0 then Environment:='Table' else Environment:='Figure';
        Continue;
      end;
      if Copy(Source,P,1)='*' then Inc(P);
      if SectionIndex(Command)>=0 then Group:=0
      else if (Command='caption') or (Command='captionof') then Group:=1
      else if (Command='label') or (Command='tag') then Group:=2
      else if IsTeXInputCommand(Command) then Group:=3;
      if (Group<0) or ((I<0) and (Group<>3)) then Continue;
      if Group=3 then Target:=ReadTeXInput(Source,Command,P).Target
      else begin
        if Command='captionof' then begin
          Caption:=ReadTeXGroup(Source,P,'{','}');
          if Caption<>'' then Caption[1]:=UpCase(Caption[1]);
        end else if Group=1 then Caption:=Environment;
        SkipTeXSpace(Source,P); if Copy(Source,P,1)='[' then ReadTeXGroup(Source,P,'[',']');
        SkipTeXSpace(Source,P); ContentStart:=P; Target:=ReadTeXGroup(Source,P,'{','}');
      end;
      if Group in [0,1] then begin
        Target:=ReferenceTitle(Target);
        if Caption<>'' then Caption:=Caption+': ';
        Caption:=Caption+StringReplace(StringReplace(Target,'{','',[rfReplaceAll]),'}','',[rfReplaceAll]);
      end else Caption:=Command+': '+Target;
      if N=Length(Result) then SetLength(Result,2*N+16);
      Result[N].Caption:=Caption; Result[N].Command:=Command; Result[N].Target:=Target;
      Result[N].BlockIndex:=I; Result[N].Offset:=A; Result[N].Group:=Group;
      Result[N].Depth:=SectionIndex(Command); Inc(N);
      { Labels inside captions and heading arguments still belong in the index. }
      if (Group in [0,1]) and (Copy(Source,ContentStart,1)='{') then P:=ContentStart+1;
    end;
    Inc(Base,Length(Source)); if I<0 then Inc(Base,BodyDelta);
  end;
  SetLength(Result,N);
end;
end.
