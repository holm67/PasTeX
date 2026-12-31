unit TeXSourceFormat;
{ SPDX-License-Identifier: GPL-3.0-or-later }
{$mode objfpc}{$H+}
interface
uses TeXMacros, SourceRanges;
function FormatTeXFragment(const Source:string; Macros:TMacroRegistry; out Edits:TSourceEdits):string;
implementation
uses SysUtils, Math, MathCommands;
function FormatTeXFragment(const Source:string; Macros:TMacroRegistry; out Edits:TSourceEdits):string;
type TEnvironment=record Name:string; Grid:Boolean; end;
var Stack:array of TEnvironment; Depth,P,Q,A,I,Count:Integer; Command,Environment,Indent,Ending:string;
  function Supported(const Name:string):Boolean;
  begin
    Result:=(Pos('|'+Name+'|','|itemize|enumerate|description|quote|quotation|verse|center|flushleft|flushright|'+
      'subequations|tabular|tabular*|longtable|figure|figure*|table|table*|minipage|multicols|multicols*|')>0) or
      (EquationKind(Name) in GridEquations+[ekEquation]) or
      (MathGridKind(Name)<>mgNone) or ((Macros<>nil) and Macros.IsTheorem(Name));
  end;
  procedure LineAt(Offset,Level:Integer; InsertBreak:Boolean);
  var Left,Right,J,Lines:Integer; Text:string;
  begin
    Left:=Offset; Right:=Offset;
    while (Left>0) and (Source[Left] in [' ',#9,#10,#13]) do Dec(Left);
    while (Right<Length(Source)) and (Source[Right+1] in [' ',#9,#10,#13]) do Inc(Right);
    Lines:=0; for J:=Left+1 to Right do if SourceLineEndsAt(Source,J) then Inc(Lines);
    if not InsertBreak and (Lines=0) then Exit;
    { Never add blank paragraphs or alter whitespace after a percent comment. }
    if Right=Length(Source) then Exit;
    Text:=''; for J:=1 to Max(1,Lines) do Text:=Text+Ending;
    Text:=Text+Indent+StringOfChar(' ',Level*2);
    if Left=0 then Text:=Indent+StringOfChar(' ',Level*2);
    Edits.Add(Source,Left,Right,Text);
  end;
begin
  Edits:=Default(TSourceEdits); Depth:=0; Stack:=nil; P:=1; Ending:=SourceLineBreak(Source);
  while (P<=Length(Source)) and (Source[P] in [' ',#9]) do Inc(P);
  Indent:=Copy(Source,1,P-1);
  while P<=Length(Source) do begin
    if Source[P]='%' then begin P:=TeXLineEnd(Source,P); Continue; end;
    if SourceLineEndsAt(Source,P) then begin
      if Depth>0 then LineAt(P,Depth,False); Inc(P); Continue;
    end;
    if Source[P]<>'\' then begin Inc(P); Continue; end;
    Q:=P;
    if SkipTeXLiteral(Source,Q) or ReadTeXDefinition(Source,Q) or ReadTeXTheoremDefinition(Source,Q) then begin P:=Q; Continue; end;
    A:=P-1; Command:=ReadTeXCommand(Source,P);
    if Command='begin' then begin
      Environment:=ReadTeXGroup(Source,P,'{','}');
      if Copy(Source,P-1,1)<>'}' then Continue;
      if not Supported(Environment) then begin
        { Unknown environments may change catcodes or treat whitespace as data. }
        Q:=Pos('\end{'+Environment+'}',Copy(Source,P,MaxInt));
        if Q>0 then Inc(P,Q-1+Length(Environment)+6) else P:=Length(Source)+1;
        Continue;
      end;
      Q:=P; ReadTeXGroup(Source,Q,'[',']'); if Copy(Source,Q-1,1)=']' then P:=Q;
      Count:=0;
      if (MathGridKind(Environment) in [mgArray,mgSubarray]) or (Environment='tabular') or (Environment='longtable') or
        HasAlignmentCount(Environment) or (Environment='minipage') or
        (Environment='multicols') or (Environment='multicols*') then Count:=1;
      if Environment='tabular*' then Count:=2;
      for I:=1 to Count do ReadTeXGroup(Source,P,'{','}');
      if (Count>0) and (Copy(Source,P-1,1)<>'}') then Continue;
      if Depth>0 then LineAt(A,Depth,True);
      SetLength(Stack,Depth+1); Stack[Depth].Name:=Environment;
      Stack[Depth].Grid:=(MathGridKind(Environment)<>mgNone) or (EquationKind(Environment) in GridEquations) or
        (Environment='tabular') or (Environment='tabular*') or (Environment='longtable');
      Inc(Depth); LineAt(P-1,Depth,True);
    end else if Command='end' then begin
      Environment:=ReadTeXGroup(Source,P,'{','}');
      if (Depth>0) and (Stack[Depth-1].Name=Environment) then begin Dec(Depth); LineAt(A,Depth,True); end;
    end else if (Command='item') and (Depth>0) and
      ((Stack[Depth-1].Name='itemize') or (Stack[Depth-1].Name='enumerate') or (Stack[Depth-1].Name='description')) then
      LineAt(A,Depth,True)
    else if (Command='\') and (Depth>0) and Stack[Depth-1].Grid then begin
      if Copy(Source,P,1)='*' then Inc(P);
      Q:=P; ReadTeXGroup(Source,Q,'[',']'); if Copy(Source,Q-1,1)=']' then P:=Q;
      LineAt(P-1,Depth,True);
    end;
  end;
  Result:=Edits.Apply(Source);
end;
end.
