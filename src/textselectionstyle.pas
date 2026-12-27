unit TextSelectionStyle;
{ SPDX-License-Identifier: GPL-3.0-or-later }
{$mode objfpc}{$H+}
interface
uses Classes, MathModel, TeXMacros, TeXTextStyle, TeXStyles, TeXContext, SourceRanges;
type
  { A read-only parse shared by source editing in both document layouts. }
  TSourceFields=class
    Content:string;
    Root:TMathNode;
    Fields:TList;
    constructor Create(const Text:string; Registry:TMacroRegistry);
    destructor Destroy; override;
    function FieldAt(Offset:Integer):TMathNode;
  end;
  TTeXTextSelection=record
    Style:TTeXTextStyle;
    Valid,Bold,Italic,SmallCaps,Slanted,Upright,Underlined:Boolean;
  end;
function QueryTextSelectionStyle(Fields:TList; Current:TMathNode; A,B:Integer;
  const Base:TTeXTextStyle; Styles:TTeXStyles; Context:TTeXContext;
  const Directory:string; const Ranges:TSourceRanges=nil; Indexed:Boolean=False):TTeXTextSelection;
function TextSelectionStyleActive(const Selection:TTeXTextSelection; const Command:string):Boolean;
implementation
uses SysUtils, TeXSectioning, ParagraphModel;
constructor TSourceFields.Create(const Text:string; Registry:TMacroRegistry);
begin
  inherited Create;
  Content:=Text; Root:=ParseParagraph(Text,Registry);
  Fields:=TList.Create; MathFields(Root,Fields);
  TMathSourceIndex.Create(Root).Free;
end;
destructor TSourceFields.Destroy;
begin Fields.Free; Root.Free; inherited Destroy; end;
function TSourceFields.FieldAt(Offset:Integer):TMathNode;
var L,R,M:Integer;
begin
  Result:=nil; L:=0; R:=Fields.Count;
  while L<R do begin
    M:=(L+R) div 2;
    if TMathNode(Fields[M]).SourceOffset<=Offset then L:=M+1 else R:=M;
  end;
  if L=0 then Exit;
  Result:=TMathNode(Fields[L-1]);
  if Offset>Result.SourceOffset+Length(Result.Text) then Result:=nil;
end;
function QueryTextSelectionStyle(Fields:TList; Current:TMathNode; A,B:Integer;
  const Base:TTeXTextStyle; Styles:TTeXStyles; Context:TTeXContext;
  const Directory:string; const Ranges:TSourceRanges; Indexed:Boolean):TTeXTextSelection;
var I,J,L,R:Integer; N:TMathNode; Style:TTeXTextStyle; Included,Underlined:Boolean; Index:TMathSourceIndex;
  procedure InheritedStyle(Node:TMathNode; var Value:TTeXTextStyle);
  var P,K:Integer; Command:string; Heading:THeadingFormat; Theorem:TTheoremInfo; Previous:TMathNode;
  begin
    if Node=nil then Exit;
    InheritedStyle(Node.Parent,Value);
    if Node.Parent<>nil then for K:=0 to Node.Parent.Children.Count-1 do begin
      Previous:=TMathNode(Node.Parent.Children[K]); if Previous=Node then Break;
      if not (Previous.Kind in [mkUnknownCommand,mkTextCommand]) then Continue;
      P:=1; Command:=ReadTeXCommand(Previous.TeX,P);
      if IsTextStyleSwitch(Command) then ApplyTextStyle(Value,Previous.TeX,Directory);
    end;
    if (Node.Kind=mkGroup) and (Copy(Node.Prefix,1,1)='\') and (Styles<>nil) then begin
      P:=1; Command:=ReadTeXCommand(Node.Prefix,P);
      if SectionIndex(Command)>=0 then begin
        Heading:=Styles.Heading(Command,Copy(Node.Prefix,P,1)='*');
        ApplyTextStyle(Value,Heading.Format+Heading.BeforeCode,Directory);
      end;
    end;
    if (Node.Kind=mkEnvironment) and (Context<>nil) then begin
      Theorem:=Context.Theorem(Node.Text);
      if (Theorem<>nil) and (Theorem.Style='plain') then ApplyTextStyle(Value,'\itshape',Directory);
    end;
    Command:=ProseFormatName(Node);
    if Command='\underline' then Underlined:=True
    else if Command<>'' then ApplyTextStyle(Value,Node.Prefix,Directory);
  end;
begin
  Result:=Default(TTeXTextSelection); Result.Style:=Base;
  Result.Bold:=True; Result.Italic:=True; Result.SmallCaps:=True;
  Result.Slanted:=True; Result.Upright:=True; Result.Underlined:=True;
  Index:=nil;
  if not Indexed and (Fields.Count>0) and (A<>B) then begin
    N:=TMathNode(Fields[0]); while N.Parent<>nil do N:=N.Parent;
    Index:=TMathSourceIndex.Create(N);
  end;
  try
  for I:=0 to Fields.Count-1 do begin
    if (A=B) and (Current<>nil) then begin
      if I>0 then Break;
      N:=Current;
    end else N:=TMathNode(Fields[I]);
    if Indexed then L:=N.SourceOffset else L:=MathSourceOffset(N);
    if Indexed and (L>B) then Break;
    if (N.Kind<>mkProse) or IsMathField(N) or IsCodeField(N) then Continue;
    R:=L+Length(N.Text);
    if A=B then begin if (Current=nil) and ((A<L) or (A>R)) then Continue; end
    else if (B<=L) or (A>=R) then Continue;
    if Length(Ranges)>0 then begin
      Included:=False;
      for J:=0 to High(Ranges) do if (R>Ranges[J].Start) and (L<Ranges[J].Finish) then Included:=True;
      if not Included then Continue;
    end;
    if (A<>B) and (Trim(N.Text)='') then Continue;
    Style:=Base; Underlined:=False; InheritedStyle(N,Style);
    Result.Bold:=Result.Bold and ((Style.Series='b') or (Style.Series='bx'));
    Result.Italic:=Result.Italic and ((Pos('it',Style.Shape)>0) or (Pos('sl',Style.Shape)>0));
    Result.SmallCaps:=Result.SmallCaps and (Pos('sc',Style.Shape)=1);
    Result.Slanted:=Result.Slanted and (Pos('sl',Style.Shape)>0);
    Result.Upright:=Result.Upright and ((Style.Shape='n') or (Style.Shape='sc'));
    Result.Underlined:=Result.Underlined and Underlined;
    if not Result.Valid then Result.Style:=Style
    else begin
      if Result.Style.Family<>Style.Family then Result.Style.Family:='';
      if Result.Style.Series<>Style.Series then Result.Style.Series:='';
      if Result.Style.Shape<>Style.Shape then Result.Style.Shape:='';
      if (Result.Style.SizeName<>Style.SizeName) or (Abs(Result.Style.Points-Style.Points)>0.001) then begin
        Result.Style.SizeName:=''; Result.Style.Points:=0;
      end;
    end;
    Result.Valid:=True;
  end;
  finally Index.Free; end;
end;
function TextSelectionStyleActive(const Selection:TTeXTextSelection; const Command:string):Boolean;
begin
  Result:=False; if not Selection.Valid then Exit;
  case Command of
    '\textbf':Result:=Selection.Bold;
    '\textmd':Result:=Selection.Style.Series='m';
    '\textit','\emph':Result:=Selection.Italic;
    '\textsl':Result:=Selection.Slanted;
    '\textsc':Result:=Selection.SmallCaps;
    '\textup':Result:=Selection.Upright;
    '\underline':Result:=Selection.Underlined;
    '\textsf':Result:=Selection.Style.Family=Selection.Style.Sans;
    '\texttt':Result:=Selection.Style.Family=Selection.Style.Mono;
    '\textrm':Result:=Selection.Style.Family=Selection.Style.Roman;
  end;
end;
end.
