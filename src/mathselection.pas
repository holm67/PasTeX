unit MathSelection;
{ SPDX-License-Identifier: GPL-3.0-or-later }
{$mode objfpc}{$H+}{$modeswitch advancedrecords}
interface
uses Classes,SysUtils,Types,Math,Graphics,LazUTF8,MathModel,TeXMacros,ParagraphModel,
  TeXLayout,TeXContext,DraftLayout,PreviewImage,SourceRanges;
function WordCaret(const Text:string; Caret,Direction:Integer):Integer;
procedure WordSelection(const Text:string; Caret:Integer; out First,After:Integer);
function InterwordSpace(const Text:string; Caret:Integer; out First,After:Integer):Boolean;
function TableCellSelection(Root:TMathNode; Anchor,Focus:Integer; out Table:TMathNode;
  out Top,Left,Bottom,Right:Integer):Boolean;
function TableCellSourceRanges(Table:TMathNode; Top,Left,Bottom,Right:Integer):TSourceRanges;
procedure ReadMathRegions(const Data:string; Page,Width,Height:Integer; Fields:TList; out Regions:TDraftRegions);
procedure MergeMathRegions(Layout:TTeXLayout; Fields:TList; const Source:string; var Regions:TDraftRegions);
procedure AddMathFormulaRegions(Root:TMathNode; Layout:TTeXLayout; Fields:TList; Width,Height:Integer; Paragraph:Boolean; var Regions:TDraftRegions);
procedure NormalizeMathSelection(Root:TMathNode; var A,B:Integer; const Source:string);
type
  TMathDelimiters=record
  private
    FReady:Boolean;
    FItems:array of record
      Bounds:TRect;
      Left,Right,Start,Finish:Integer;
    end;
    procedure Measure(Root:TMathNode; const Regions:TDraftRegions);
  public
    procedure Clear;
    function Hit(Root:TMathNode; const Regions:TDraftRegions; X,Y:Integer; out Offset:Integer):Boolean;
  end;
function NearestTextStop(const Region:TDraftRegion; X,Y:Integer):Integer;
function HitMathField(const Regions:TDraftRegions; Fields:TMathFieldIndex;
  X,Y:Integer; out Hit,Stop:Integer):TMathNode;
function MathSelectionRects(Root:TMathNode; Fields:TMathFieldIndex; const Regions:TDraftRegions;
  A,B:Integer; Slide:Integer=0):TSelectionRects;
type
  TParagraphSelection=class
  private
    FRoot:TMathNode;
    FSource:string;
    FFields:TList;
    FFieldIndex:TMathFieldIndex;
    FDelimiters:TMathDelimiters;
    FRegions:TDraftRegions;
    FScale:Double;
  public
    constructor Create(const Source,Header,XML,Positions:string; Registry:TMacroRegistry;
      Page,Width,Height,ViewWidth:Integer; Canvas:TCanvas; Context:TTeXContext=nil; const Directory:string=''; Offset:Integer=-1);
    destructor Destroy; override;
    procedure Normalize(var A,B:Integer);
    function HitOffset(X,Y:Integer):Integer;
    function Rects(A,B:Integer):TSelectionRects;
  end;
implementation
uses TeXEnvironmentSelection, TeXTables, TeXUnicode, fgl;

function WordCaret(const Text:string; Caret,Direction:Integer):Integer;
var P,Q,LineEnd:Integer; C:TWordClass; Newline:Boolean;
begin
  P:=FieldByteOffset(Text,Caret); Result:=Caret;
  if Direction<0 then
    while WordChar(Text,P,-1,Q)=wcGap do begin P:=Q; Dec(Result); end;
  C:=WordChar(Text,P,Direction,Q);
  if C=wcWord then
    repeat P:=Q; Inc(Result,Direction) until WordChar(Text,P,Direction,Q)<>wcWord
  else if C=wcOther then begin P:=Q; Inc(Result,Direction); end;
  if Direction>0 then begin
    LineEnd:=Result; Newline:=False;
    while WordChar(Text,P,1,Q)=wcGap do begin
      if Text[P+1] in [#10,#13] then Newline:=True;
      P:=Q; Inc(Result);
    end;
    if Newline and (P=Length(Text)) and (LineEnd>Caret) then Result:=LineEnd;
  end;
end;

procedure WordSelection(const Text:string; Caret:Integer; out First,After:Integer);
var P,Q,R:Integer;
begin
  First:=Caret; After:=Caret; if Text='' then Exit;
  P:=FieldByteOffset(Text,Caret); R:=P;
  while WordChar(Text,P,-1,Q)=wcWord do begin P:=Q; Dec(First); end;
  while WordChar(Text,R,1,Q)=wcWord do begin R:=Q; Inc(After); end;
  if First=After then begin
    if R=Length(Text) then Dec(First) else Inc(After);
  end;
end;

function InterwordSpace(const Text:string; Caret:Integer; out First,After:Integer):Boolean;
var A,B,P,Lines:Integer;
begin
  P:=FieldByteOffset(Text,Caret); A:=P; B:=P; Lines:=0;
  while (A>0) and (Text[A] in [' ',#9,#10,#13]) do begin
    if Text[A]=#10 then Inc(Lines); Dec(A);
  end;
  while (B<Length(Text)) and (Text[B+1] in [' ',#9,#10,#13]) do begin
    Inc(B); if Text[B]=#10 then Inc(Lines);
  end;
  First:=Caret-(P-A); After:=Caret+(B-P);
  Result:=(A<>B) and (Lines<2);
end;

type
  TFieldIDs=specialize TFPGMap<Integer,Integer>;
  { Each field can span several lines. Keep these regions in drawing order
    and bound the storage by the region count even for sparse field IDs. }
  TRegionIndex=record
    Regions:TDraftRegions;
    Heads,Links:array of Integer;
    procedure Build(const Data:TDraftRegions; Slide:Integer=0);
    function Next(ID:Integer; var I:Integer):Boolean; inline;
  end;
procedure TRegionIndex.Build(const Data:TDraftRegions; Slide:Integer);
var I,B,N:Integer;
begin
  Regions:=Data; N:=1; while N<Length(Data) do N:=N*2;
  SetLength(Heads,N); SetLength(Links,Length(Data));
  for I:=High(Data) downto 0 do begin
    if (Slide>0) and (Data[I].Slide<>0) and (Data[I].Slide<>Slide) then Continue;
    B:=Data[I].ID and (N-1); Links[I]:=Heads[B]; Heads[B]:=I+1;
  end;
end;
function TRegionIndex.Next(ID:Integer; var I:Integer):Boolean;
begin
  if I<0 then I:=Heads[ID and High(Heads)]-1 else I:=Links[I]-1;
  while (I>=0) and (Regions[I].ID<>ID) do I:=Links[I]-1;
  Result:=I>=0;
end;
function FieldIDs(Capacity:Integer):TFieldIDs;
begin
  Result:=TFieldIDs.Create; Result.Sorted:=True; Result.Duplicates:=dupIgnore;
  Result.Capacity:=Capacity;
end;
function TableCellSelection(Root:TMathNode; Anchor,Focus:Integer; out Table:TMathNode;
  out Top,Left,Bottom,Right:Integer):Boolean;
var A,B:TMathNode; R1,C1,R2,C2,R,C,X,Y,Before:Integer; Model:TTeXTable; Span:TTableSpan;
  procedure FindCells(N:TMathNode; var Pos:Integer);
  var I,L:Integer;
  begin
    L:=Pos; Inc(Pos,Length(N.Prefix));
    if N.Kind in MathTextKinds then Inc(Pos,Length(N.Text));
    for I:=0 to N.Children.Count-1 do begin
      FindCells(TMathNode(N.Children[I]),Pos);
      if (A<>nil) and (B<>nil) then Exit;
    end;
    if N.Kind=mkTableCell then begin
      if (A=nil) and (Anchor>=L) and (Anchor<=Pos) then A:=N;
      if (B=nil) and (Focus>=L) and (Focus<=Pos) then B:=N;
    end;
    Inc(Pos,Length(N.Suffix));
  end;
begin
  Result:=False; Table:=nil; Top:=0; Left:=0; Bottom:=0; Right:=0;
  if (Root=nil) or (Anchor<0) or (Focus<0) or (Anchor=Focus) then Exit;
  A:=nil; B:=nil; Before:=Root.SourceStart;
  FindCells(Root,Before);
  if (A=nil) or (B=nil) or (A=B) or (A.Parent.Parent<>B.Parent.Parent) then Exit;
  Table:=A.Parent.Parent; if Table.Kind<>mkTable then begin Table:=nil; Exit; end;
  R1:=Table.Children.IndexOf(A.Parent); C1:=A.Parent.Children.IndexOf(A);
  R2:=Table.Children.IndexOf(B.Parent); C2:=B.Parent.Children.IndexOf(B);
  Top:=Min(R1,R2); Left:=Min(C1,C2); Bottom:=Max(R1,R2); Right:=Max(C1,C2); Result:=True;
  Model:=ReadOnlyTable(Table);
  if (Model=nil) or (Bottom>=Model.Rows.Count) or (Right>=Model.Columns.Count) then begin
    Table:=nil; Exit(False);
  end;
  if not Model.HasSpans then Exit;
  repeat
    Before:=Top+Left-Bottom-Right;
    for R:=Top to Bottom do for C:=Left to Right do begin
      X:=R; Y:=C; Model.CellOwner(X,Y); Span:=Model.CellSpan(X,Y);
      Top:=Min(Top,Min(X,X+Span.Rows+1)); Bottom:=Max(Bottom,Max(X,X+Span.Rows-1));
      Left:=Min(Left,Y); Right:=Max(Right,Y+Span.Columns-1);
    end;
    Top:=Max(0,Top); Bottom:=Min(Model.Rows.Count-1,Bottom); Right:=Min(Model.Columns.Count-1,Right);
  until Before=Top+Left-Bottom-Right;
end;
function TableCellSourceRanges(Table:TMathNode; Top,Left,Bottom,Right:Integer):TSourceRanges;
var R,C,N,P,A,Base:Integer; Row:TTableRow; S,Count:string; Model:TTeXTable;
begin
  Model:=ReadOnlyTable(Table); Result:=nil;
  if (Model=nil) or (Top<0) or (Bottom>=Model.Rows.Count) or (Left<0) or (Right>=Model.Columns.Count) then Exit;
  Base:=Table.SourceStart; N:=0;
  for R:=Top to Bottom do Inc(N,Max(0,Min(Right+1,TTableRow(Model.Rows[R]).Cells.Count)-Left));
  SetLength(Result,N); N:=0;
  for R:=Top to Bottom do begin
    Row:=TTableRow(Model.Rows[R]);
    for C:=Left to Min(Right,Row.Cells.Count-1) do begin
      S:=Row.Cells[C]; if S=CoveredTableCell then S:='';
      Result[N].Start:=Base+Row.Starts[C]; Result[N].Finish:=Result[N].Start+Length(S);
      { A one-cell multicolumn stores local vertical borders. Copy or erase
        its body while preserving that structural wrapper. }
      P:=1; SkipTeXSpace(S,P);
      if ReadTeXCommand(S,P)='multicolumn' then begin
        Count:=ReadTeXGroup(S,P,'{','}'); ReadTeXGroup(S,P,'{','}'); SkipTeXSpace(S,P); A:=P;
        if (Trim(Count)='1') and (Copy(S,P,1)='{') then begin
          ReadTeXGroup(S,P,'{','}');
          Result[N].Finish:=Result[N].Start+Max(A,P-2); Inc(Result[N].Start,A);
        end;
      end;
      Result[N].Row:=R-Top; Result[N].Col:=C-Left; Inc(N);
    end;
  end;
end;
procedure ReadMathRegions(const Data:string; Page,Width,Height:Integer; Fields:TList; out Regions:TDraftRegions);
const Scale=120/(65536*72.27);
var Lines,Values:TStringList; I,J,N,ID,X,Y,W,H,D:Integer; Index:TMathFieldIndex; Field:TMathNode;
    Starts:array of record ID,Region,Baseline:Integer; end;
begin
  SetLength(Regions,0); Starts:=nil;
  if Data='' then Exit;
  Lines:=TStringList.Create; Values:=TStringList.Create;
  try
    Lines.Text:=Data; Values.StrictDelimiter:=True; Values.Delimiter:='|';
    for I:=0 to Lines.Count-1 do
    begin
      Values.DelimitedText:=Lines[I];
      if Values.Count=7 then
      begin
        if StrToIntDef(Values[0],0)<>Page then Continue;
        Values.Delete(0);
      end;
      if Values.Count<>6 then Continue;
      ID:=StrToIntDef(Trim(Values[0]),-1);
      if (Values[1]='S') or (Values[1]='E') then
      begin
        X:=Round(StrToFloatDef(Values[2],0)*Scale);
        Y:=Height-Round(StrToFloatDef(Values[3],0)*Scale);
        H:=Max(1,Round(StrToFloatDef(Values[4],0)*Scale));
        D:=Max(0,Round(StrToFloatDef(Values[5],0)*Scale));
        if Values[1]='S' then
        begin
          N:=Length(Regions); SetLength(Regions,N+1);
          Regions[N].ID:=ID; Regions[N].Bounds:=Rect(X,Y-H,X+1,Y+D); Regions[N].DefinitionArgument:=-1;
          J:=Length(Starts); SetLength(Starts,J+1);
          Starts[J].ID:=ID; Starts[J].Region:=N; Starts[J].Baseline:=Y;
        end
        else for J:=High(Starts) downto 0 do
          if Starts[J].ID=ID then
          begin
            N:=Starts[J].Region;
            if Abs(Starts[J].Baseline-Y)<=2 then
              Regions[N].Bounds.Right:=Max(Regions[N].Bounds.Left+1,X)
            else
            begin
              { A hyphenated word has a region on each of its end lines. }
              Regions[N].Bounds.Right:=Width-Round(6*120/72.27);
              N:=Length(Regions); SetLength(Regions,N+1);
              Regions[N].ID:=ID; Regions[N].DefinitionArgument:=-1;
              Regions[N].Bounds:=Rect(Round(6*120/72.27),Y-H,X,Y+D);
            end;
            Break;
          end;
        Continue;
      end;
      X:=Round(StrToFloatDef(Values[1],0)*Scale);
      Y:=Height-Round(StrToFloatDef(Values[2],0)*Scale);
      W:=Max(1,Round(StrToFloatDef(Values[3],0)*Scale));
      H:=Max(1,Round(StrToFloatDef(Values[4],0)*Scale));
      D:=Max(0,Round(StrToFloatDef(Values[5],0)*Scale));
      N:=Length(Regions); SetLength(Regions,N+1);
      Regions[N].ID:=ID; Regions[N].Bounds:=Rect(X,Y-H,X+W,Y+D); Regions[N].Baseline:=H; Regions[N].DefinitionArgument:=-1;
    end;
  finally Values.Free; Lines.Free; end;
  Index:=TMathFieldIndex.Create;
  try
    Index.Build(Fields);
    for I:=0 to High(Regions) do begin
      Field:=Index.Find(Regions[I].ID);
      if Field<>nil then Regions[I].CharCount:=UTF8Length(Field.Text);
    end;
  finally Index.Free; end;
end;
procedure MergeMathRegions(Layout:TTeXLayout; Fields:TList; const Source:string; var Regions:TDraftRegions);
var Covered:TFieldIDs; Index:TMathFieldIndex;
  procedure MergeMarkers;
  var I,N,Count,PDFCount:Integer; A:TTeXAnchor; Field:TMathNode;
  begin
    { Compact the TeX markers once. A PDF text run replaces every marker for
      its field, including fragments of words split across lines. }
    PDFCount:=Length(Layout.Anchors);
    for I:=0 to PDFCount-1 do Covered.Add(Layout.Anchors[I].ID);
    Count:=0;
    for I:=0 to High(Regions) do
      if Covered.IndexOf(Regions[I].ID)<0 then begin
        if I<>Count then Regions[Count]:=Regions[I];
        Inc(Count);
      end;
    SetLength(Regions,Count+PDFCount);
    for I:=0 to PDFCount-1 do begin
      A:=Layout.Anchors[I]; N:=Count+I;
      Regions[N]:=Default(TDraftRegion);
      Regions[N].ID:=A.ID; Regions[N].Bounds:=A.Bounds; Regions[N].DefinitionArgument:=-1;
      Regions[N].FirstChar:=A.FirstChar; Regions[N].CharCount:=A.CharCount; Regions[N].Stops:=A.Stops;
    end;
    { Preserve the first source marker for each field absent from PDF text. }
    for I:=0 to Count-1 do begin
      if Covered.IndexOf(Regions[I].ID)>=0 then Continue;
      Field:=Index.Find(Regions[I].ID); if Field=nil then Continue;
      Covered.Add(Field.ID);
      A:=Default(TTeXAnchor); A.ID:=Field.ID; A.SourceStart:=MathSourceOffset(Field); A.SourceLength:=Length(Field.Text);
      A.FirstChar:=Regions[I].FirstChar; A.CharCount:=Regions[I].CharCount; A.Stops:=Regions[I].Stops; A.Bounds:=Regions[I].Bounds;
      A.Text:=Field.Text; A.FontName:='Latin Modern Roman'; A.Color:=clBlack;
      A.FontHeight:=Max(10,A.Bounds.Bottom-A.Bounds.Top); A.Baseline:=Regions[I].Baseline;
      if A.Baseline=0 then A.Baseline:=A.FontHeight*4 div 5;
      N:=Length(Layout.Anchors); SetLength(Layout.Anchors,N+1); Layout.Anchors[N]:=A;
    end;
  end;
  procedure AddEmptyFields;
  var I,J,K,N,Reference,Previous,Closest,Position,Distance,RowStart,RowEnd:Integer;
      A:TTeXAnchor; Field,Candidate,Child:TMathNode;
    function LaterFragment(Other:Integer):Boolean; inline;
    begin
      with Layout.Anchors[K] do
        Result:=(ID=Layout.Anchors[Other].ID) and (FirstChar>Layout.Anchors[Other].FirstChar) and
          (SourceStart+SourceLength<=Position);
    end;
  begin
    for I:=0 to Fields.Count-1 do begin
      Field:=TMathNode(Fields[I]);
      if (Field.Kind<>mkText) or (Field.Text<>'') or (Covered.IndexOf(Field.ID)>=0) then Continue;
      Position:=MathSourceOffset(Field); RowStart:=0; RowEnd:=Length(Source);
      if (Field.Parent<>nil) and (Field.Parent.Kind=mkRow) then
        for J:=0 to Field.Parent.Children.Count-1 do begin
          Child:=TMathNode(Field.Parent.Children[J]);
          if Child.RowBreak then
            if MathSourceOffset(Child)<Position then RowStart:=MathSourceOffset(Child)+MathSourceLength(Child)
            else begin RowEnd:=MathSourceOffset(Child); Break; end;
        end;
      Reference:=-1; Previous:=-1; Closest:=MaxInt;
      for K:=0 to High(Layout.Anchors) do begin
        if Layout.Anchors[K].CharCount=0 then Continue;
        Candidate:=Index.Find(Layout.Anchors[K].ID);
        if (Candidate=nil) or (MathSourceOffset(Candidate)<RowStart) or (MathSourceOffset(Candidate)>RowEnd) then Continue;
        with Layout.Anchors[K] do begin
          if (SourceStart+SourceLength<=Position) and ((Previous<0) or
             (SourceStart>Layout.Anchors[Previous].SourceStart) or LaterFragment(Previous)) then Previous:=K;
          if Candidate.Parent<>Field.Parent then Continue;
          Distance:=Abs(SourceStart-Position);
          if (Distance<Closest) or ((Distance=Closest) and (Reference>=0) and
             ((SourceStart<Layout.Anchors[Reference].SourceStart) or LaterFragment(Reference))) then begin
            Reference:=K; Closest:=Distance;
          end;
        end;
      end;
      if Reference<0 then Continue;
      A:=Layout.Anchors[Reference];
      if (Previous>=0) and (Layout.Anchors[Previous].Bounds.Bottom>A.Bounds.Top) and
         (Layout.Anchors[Previous].Bounds.Top<A.Bounds.Bottom) then
        A.Bounds.Left:=Layout.Anchors[Previous].Bounds.Right
      else A.Bounds.Left:=Max(0,A.Bounds.Left-3);
      A.Bounds.Right:=A.Bounds.Left+3; A.ID:=Field.ID; A.IsContainer:=False;
      A.SourceStart:=Position; A.SourceLength:=0; A.FirstChar:=0; A.CharCount:=0;
      A.Text:=''; A.Stops:=nil; SetLength(A.Stops,1);
      N:=Length(Layout.Anchors); SetLength(Layout.Anchors,N+1); Layout.Anchors[N]:=A;
      N:=Length(Regions); SetLength(Regions,N+1); Regions[N].ID:=A.ID; Regions[N].Bounds:=A.Bounds;
      Regions[N].DefinitionArgument:=-1; Regions[N].Stops:=A.Stops;
    end;
  end;
begin
  if (Length(Regions)=0) and (Length(Layout.Anchors)=0) then Exit;
  Covered:=FieldIDs(Length(Regions)+Length(Layout.Anchors)); Index:=TMathFieldIndex.Create;
  try
    Index.Build(Fields); MergeMarkers; AddEmptyFields;
  finally Index.Free; Covered.Free; end;
end;
procedure AddMathFormulaRegions(Root:TMathNode; Layout:TTeXLayout; Fields:TList; Width,Height:Integer; Paragraph:Boolean; var Regions:TDraftRegions);
var Formulas:TList; Index:TMathFieldIndex; Bounds:array of TRect;
    Present:array of Boolean; I,J,K:Integer; P,Owner,Node:TMathNode;
    R:TRect; A:TTeXAnchor; RootText,Text:string;
  procedure Collect(Node:TMathNode);
  var I:Integer;
  begin
    if (Node.Kind=mkFormula) or ((Node=Root) and not Paragraph) then begin Formulas.Add(Node); Exit; end;
    for I:=0 to Node.Children.Count-1 do Collect(TMathNode(Node.Children[I]));
  end;
begin
  Formulas:=TList.Create; Index:=TMathFieldIndex.Create;
  try
    Collect(Root); if Formulas.Count=0 then Exit;
    Index.Build(Fields); SetLength(Bounds,Formulas.Count); SetLength(Present,Formulas.Count);
    { Resolve each region once instead of rescanning every field for every
      formula. Only the outermost formula owns a paragraph container. }
    for I:=0 to High(Regions) do begin
      P:=Index.Find(Regions[I].ID); Owner:=nil;
      while P<>nil do begin
        if (P.Kind=mkFormula) or ((P=Root) and not Paragraph) then Owner:=P;
        P:=P.Parent;
      end;
      if Owner=nil then Continue;
      J:=Formulas.IndexOf(Owner); if J<0 then Continue;
      R:=Regions[I].Bounds;
      if not Present[J] then Bounds[J]:=R
      else Bounds[J]:=Rect(Min(Bounds[J].Left,R.Left),Min(Bounds[J].Top,R.Top),
        Max(Bounds[J].Right,R.Right),Max(Bounds[J].Bottom,R.Bottom));
      Present[J]:=True;
    end;
    RootText:=Trim(Root.TeX);
    for J:=0 to Formulas.Count-1 do begin
      Node:=TMathNode(Formulas[J]); Text:=Node.TeX;
      R:=Bounds[J];
      if RootText=Trim(Text) then begin R:=Rect(8,8,Max(9,Width-8),Max(9,Height-8)); Present[J]:=True; end;
      if not Present[J] then Continue;
      InflateRect(R,2,2);
      K:=Length(Regions); SetLength(Regions,K+1);
      Regions[K].ID:=Node.ID; Regions[K].Bounds:=R; Regions[K].DefinitionArgument:=-1;
      A:=Default(TTeXAnchor); A.ID:=Node.ID; A.IsContainer:=True;
      A.Bounds:=R; InflateRect(A.Bounds,-2,-2);
      A.SourceStart:=Node.SourceStart; A.SourceLength:=MathSourceLength(Node);
      A.Text:=Text; A.FontName:='Latin Modern Math'; A.Color:=clBlack; A.FontHeight:=16;
      A.Baseline:=(R.Bottom-R.Top)*4 div 5;
      K:=Length(Layout.Anchors); SetLength(Layout.Anchors,K+1); Layout.Anchors[K]:=A;
    end;
  finally Index.Free; Formulas.Free; end;
end;

procedure NormalizeMathSelection(Root:TMathNode; var A,B:Integer; const Source:string);
var PreviousA,PreviousB:Integer; SourceIndex:TMathSourceIndex;
  procedure Expand(Node:TMathNode);
  var I,J,K,L,R,AL,AR:Integer; Arg,Base:TMathNode; Inside:Boolean;
  begin
    L:=Node.SourceStart; R:=L+MathSourceLength(Node);
    if (A>=R) or (B<=L) then Exit;
    if (Node.Kind=mkGroup) and (Node.Prefix<>'') and (Node.Prefix[1] in ['^','_']) and
       (Node.Parent<>nil) and (Node.Parent.Kind=mkRow) and ((A<=L) or (B>=R)) then
    begin
      J:=Node.Parent.Children.IndexOf(Node); K:=J-1;
      while K>=0 do
      begin
        Base:=TMathNode(Node.Parent.Children[K]);
        if ((Base.Kind=mkText) and (Trim(Base.Text)='')) or
           ((Base.Kind=mkGroup) and (Base.Prefix<>'') and (Base.Prefix[1] in ['^','_'])) then Dec(K)
        else Break;
      end;
      if K>=0 then
      begin
        Base:=TMathNode(Node.Parent.Children[K]);
        AL:=Base.SourceStart;
        if (Base.Kind=mkText) and (UTF8Length(TrimRight(Base.Text))>1) then
          Inc(AL,Length(UTF8Copy(TrimRight(Base.Text),1,UTF8Length(TrimRight(Base.Text))-1)));
        A:=Min(A,AL);
        for I:=K+1 to Node.Parent.Children.Count-1 do
        begin
          Arg:=TMathNode(Node.Parent.Children[I]);
          if (Arg.Kind=mkText) and (Trim(Arg.Text)='') then Continue;
          if (Arg.Kind<>mkGroup) or (Arg.Prefix='') or not (Arg.Prefix[1] in ['^','_']) then Break;
          B:=Max(B,Arg.SourceStart+MathSourceLength(Arg));
        end;
      end;
    end;
    if (A<=L) and (B>=R) then Exit;
    if (Node.Kind=mkTextCommand) or ((Node.Kind=mkCommand) and (Node.Children.Count=0)) then
    begin A:=Min(A,L); B:=Max(B,R); end;
    if (Node.Kind in [mkGroup,mkOptional,mkEnvironment,mkFormula,mkTable]) and (ProseFormatName(Node)='') and (Node.Suffix<>'') and
       ((A<MathSourceOffset(Node)) or (B>R-Length(Node.Suffix))) then
    begin A:=Min(A,L); B:=Max(B,R); end;
    if ((Node.Kind=mkCommand) and (Node.Children.Count>0)) or IsStandaloneMathGroup(Node) or
       IsDelimiterGroup(Node) then
    begin
      Inside:=False;
      for I:=0 to Node.Children.Count-1 do
      begin
        Arg:=TMathNode(Node.Children[I]); AL:=MathSourceOffset(Arg);
        AR:=AL+Arg.BodyLength;
        if (A>=AL) and (B<=AR) then Inside:=True;
      end;
      if not Inside then begin A:=Min(A,L); B:=Max(B,R); end;
    end;
    for I:=0 to Node.Children.Count-1 do Expand(TMathNode(Node.Children[I]));
  end;
begin
  if A>=B then Exit;
  SourceIndex:=TMathSourceIndex.Create(Root);
  try
  repeat
    PreviousA:=A; PreviousB:=B; Expand(Root);
  until (A=PreviousA) and (B=PreviousB);
  MatchEnvironmentSelection(Source,A,B);
  finally SourceIndex.Free; end;
end;

procedure TMathDelimiters.Clear;
begin FReady:=False; FItems:=nil; end;

procedure TMathDelimiters.Measure(Root:TMathNode; const Regions:TDraftRegions);
var Index:TRegionIndex; SourceIndex:TMathSourceIndex; Count:Integer;
  procedure Visit(Node:TMathNode);
  var I,J,L,R:Integer;
    procedure Include(Child:TMathNode);
    var K:Integer;
    begin
      K:=-1;
      while Index.Next(Child.ID,K) do begin
        L:=Min(L,Regions[K].Bounds.Left); R:=Max(R,Regions[K].Bounds.Right);
      end;
      for K:=0 to Child.Children.Count-1 do Include(TMathNode(Child.Children[K]));
    end;
  begin
    if IsDelimiterGroup(Node) then begin
      if Index.Heads=nil then Index.Build(Regions);
      L:=MaxInt; R:=-MaxInt; I:=-1;
      while Index.Next(Node.ID,I) do begin
        if L=MaxInt then for J:=0 to Node.Children.Count-1 do Include(TMathNode(Node.Children[J]));
        if L=MaxInt then Break;
        if SourceIndex=nil then SourceIndex:=TMathSourceIndex.Create(Root);
        if Count=Length(FItems) then SetLength(FItems,Max(4,2*Count));
        with FItems[Count] do begin
          Bounds:=Regions[I].Bounds;
          Left:=Max(Bounds.Left+2,Min(Bounds.Right,L));
          Right:=Min(Bounds.Right-2,Max(Bounds.Left,R));
          Start:=Node.SourceStart; Finish:=Start+MathSourceLength(Node);
        end;
        Inc(Count);
      end;
    end;
    for I:=0 to Node.Children.Count-1 do Visit(TMathNode(Node.Children[I]));
  end;
begin
  Count:=0; SourceIndex:=nil;
  try
    if (Root<>nil) and (Length(Regions)>0) then Visit(Root);
    SetLength(FItems,Count); FReady:=True;
  finally SourceIndex.Free; end;
end;

function TMathDelimiters.Hit(Root:TMathNode; const Regions:TDraftRegions; X,Y:Integer; out Offset:Integer):Boolean;
var I:Integer; Best,Area:Int64;
begin
  Result:=False; Offset:=0; Best:=High(Int64);
  if not FReady then Measure(Root,Regions);
  for I:=0 to High(FItems) do with FItems[I] do begin
    if (Y<Bounds.Top) or (Y>Bounds.Bottom) or (X<Bounds.Left-2) or (X>Bounds.Right+2) or
      ((X>Left) and (X<Right)) then Continue;
    Area:=Int64(Bounds.Width)*Bounds.Height; if Area>=Best then Continue;
    Best:=Area; Result:=True;
    if X>Bounds.Left+Bounds.Width div 2 then Offset:=Finish else Offset:=Start;
  end;
end;

function MathSelectionRects(Root:TMathNode; Fields:TMathFieldIndex; const Regions:TDraftRegions;
  A,B:Integer; Slide:Integer):TSelectionRects;
var I,J,L,R,First,Last,Top,Left,Bottom,Right:Integer; N,Table,Row,Cell:TMathNode; Box:TRect;
    SourceIndex:TMathSourceIndex; Index:TRegionIndex; Previous:TMathNode; Start,Finish:Integer;
    Columns:array of TSelectionRects;
  procedure Merge(var Bands:TSelectionRects; const Bounds:TRect);
  var K,M,After,Count:Integer; Value:TRect;
  begin
    if Bounds.Right<=Bounds.Left then Exit;
    { The current bands are sorted and disjoint. Merge the overlapping
      interval with one move, including when a fraction bridges two bands. }
    Value:=Bounds; K:=0; Count:=Length(Bands); After:=Count;
    while K<After do begin
      M:=(K+After) div 2;
      if Bands[M].Bottom<=Value.Top then K:=M+1 else After:=M;
    end;
    while (After<Count) and (Bands[After].Top<Value.Bottom) do begin
      Value:=Rect(Min(Value.Left,Bands[After].Left),Min(Value.Top,Bands[After].Top),
        Max(Value.Right,Bands[After].Right),Max(Value.Bottom,Bands[After].Bottom));
      Inc(After);
    end;
    if After=K then SetLength(Bands,Count+1);
    if (After<Count) and (After<>K+1) then Move(Bands[After],Bands[K+1],(Count-After)*SizeOf(TRect));
    if After>K+1 then SetLength(Bands,Count-After+K+1);
    Bands[K]:=Value;
  end;
  procedure AddBounds(const Bounds:TRect; Column:Word);
  begin
    if Column=0 then Merge(Result,Bounds)
    else begin
      if Length(Columns)<Column then SetLength(Columns,Column);
      Merge(Columns[Column-1],Bounds);
    end;
  end;
  procedure JoinColumns;
  var K,N:Integer;
  begin
    if Columns=nil then Exit;
    N:=Length(Result);
    for K:=0 to High(Columns) do Inc(N,Length(Columns[K]));
    SetLength(Result,N);
    for K:=High(Columns) downto 0 do if Columns[K]<>nil then begin
      Dec(N,Length(Columns[K])); Move(Columns[K][0],Result[N],Length(Columns[K])*SizeOf(TRect));
    end;
  end;
  procedure AddNode(Node:TMathNode);
  var K:Integer;
  begin
    if Index.Heads=nil then Index.Build(Regions,Slide);
    K:=-1; while Index.Next(Node.ID,K) do AddBounds(Regions[K].Bounds,Regions[K].Column);
  end;
  procedure IncludeGroup(Node:TMathNode);
  var K,L,R:Integer;
  begin
    L:=Node.SourceStart; R:=L+MathSourceLength(Node);
    if (R<A) or (L>B) then Exit;
    if (A<=L) and (B>=R) and (Node.Kind in [mkGroup,mkOptional,mkFormula,mkTable]) and (ProseFormatName(Node)='') then
      AddNode(Node);
    for K:=0 to Node.Children.Count-1 do IncludeGroup(TMathNode(Node.Children[K]));
  end;
begin
  Result:=nil; if (A>=B) or (Root=nil) or (Fields=nil) or (Length(Regions)=0) then Exit;
  SourceIndex:=TMathSourceIndex.Create(Root);
  try
  if TableCellSelection(Root,A,B,Table,Top,Left,Bottom,Right) then begin
    for I:=Top to Bottom do begin
      Row:=TMathNode(Table.Children[I]);
      for J:=Left to Min(Right,Row.Children.Count-1) do begin
        Cell:=TMathNode(Row.Children[J]);
        AddNode(Cell);
      end;
    end;
    JoinColumns;
    if Length(Result)>1 then begin
      Box:=Result[0]; for I:=1 to High(Result) do Box:=Rect(Min(Box.Left,Result[I].Left),Min(Box.Top,Result[I].Top),Max(Box.Right,Result[I].Right),Max(Box.Bottom,Result[I].Bottom));
      SetLength(Result,1); Result[0]:=Box;
    end;
    Exit;
  end;
  Previous:=nil; Start:=0; Finish:=0;
  for I:=0 to High(Regions) do begin
    if (Slide>0) and (Regions[I].Slide<>0) and (Regions[I].Slide<>Slide) then Continue;
    N:=Fields.Find(Regions[I].ID); if N=nil then Continue;
    if N<>Previous then begin
      Previous:=N; L:=MathSourceOffset(N); R:=L+Length(N.Text);
      Start:=0; Finish:=MaxInt;
      if (B<=L) or (A>=R) or (R=L) then Finish:=0
      else if not (N.Kind in [mkCommand,mkTextCommand]) then begin
        if A>L then Start:=FieldCharOffset(N.Text,A-L);
        if B<R then Finish:=FieldCharOffset(N.Text,B-L);
      end;
    end;
    if Finish=0 then Continue;
    First:=Start-Regions[I].FirstChar;
    if Finish=MaxInt then Last:=Regions[I].CharCount else Last:=Finish-Regions[I].FirstChar;
    if (Last<=0) or (First>=Regions[I].CharCount) then Continue;
    AddBounds(Regions[I].SelectedBounds(First,Last),Regions[I].Column);
  end;
  IncludeGroup(Root); JoinColumns;
  finally SourceIndex.Free; end;
end;
constructor TParagraphSelection.Create(const Source,Header,XML,Positions:string; Registry:TMacroRegistry;
  Page,Width,Height,ViewWidth:Integer; Canvas:TCanvas; Context:TTeXContext; const Directory:string; Offset:Integer);
var Previous:TTeXLayout; Draft:TParagraphDraft; Points,Size,I,J,K:Integer;
    Region:TDraftRegion; SourceIndex:TMathSourceIndex; Covered:TFieldIDs;
  function NeedsDraft:Boolean;
  var I:Integer;
  begin
    for I:=0 to FFields.Count-1 do
      if Covered.IndexOf(TMathNode(FFields[I]).ID)<0 then Exit(True);
    Result:=False;
  end;
begin
  inherited Create; FSource:=Source; FFields:=TList.Create;
  try
    FRoot:=ParseParagraph(Source,Registry);
    if not FRoot.MatchesSource(Source) then raise Exception.Create('Incomplete source');
  except
    FRoot.Free; FRoot:=TMathNode.Create(mkProse,Source); FRoot.ID:=0;
  end;
  MathFields(FRoot,FFields); if FFields.Count=0 then FFields.Add(FRoot);
  FFieldIndex:=TMathFieldIndex.Create; FFieldIndex.Build(FFields);
  FScale:=Max(0.001,ViewWidth/Max(1,Width)); Previous:=TTeXLayout.Create;
  SourceIndex:=TMathSourceIndex.Create(FRoot); Covered:=nil;
  try
    Previous.Load(XML,Page,Canvas); Previous.Bind(FRoot,Source);
    ReadMathRegions(Positions,Page,Width,Height,FFields,FRegions);
    MergeMathRegions(Previous,FFields,Source,FRegions);
    { Hit testing a compiled page must use its PDF text and TeX markers.
      A source-only layout fills missing fields without replacing PDF anchors. }
    Covered:=FieldIDs(Length(FRegions));
    for I:=0 to High(FRegions) do Covered.Add(FRegions[I].ID);
    if NeedsDraft then begin
      Draft:=TParagraphDraft.Create;
      try
        if Width<=0 then FScale:=1;
        Points:=10; if Pos('11pt',Header)>0 then Points:=11;
        if Pos('12pt',Header)>0 then Points:=12;
        Size:=Max(8,Round(Points*120*FScale/Max(1,Canvas.Font.PixelsPerInch)));
        Draft.Macros:=Registry; Draft.HeadingContext:=Header; Draft.DocumentFontSize:=Points;
        Draft.Directory:=Directory;
        if Offset<0 then Offset:=Length(Header);
        Draft.Context:=Context; Draft.ContextOffset:=Offset;
        Draft.Layout(Canvas,FRoot,Max(80,ViewWidth),True,Size,Previous,Source,FScale,Points*120*FScale/72);
        J:=Length(FRegions); SetLength(FRegions,J+Length(Draft.Regions));
        for I:=0 to High(Draft.Regions) do begin
          if Covered.IndexOf(Draft.Regions[I].ID)>=0 then Continue;
          Region:=Draft.Regions[I];
          Region.Bounds:=Rect(Round(Region.Bounds.Left/FScale),Round(Region.Bounds.Top/FScale),
            Round(Region.Bounds.Right/FScale),Round(Region.Bounds.Bottom/FScale));
          if Region.AxisWidth<>0 then begin
            Region.AxisX:=EnsureRange(Round(Region.AxisX/FScale),Low(SmallInt),High(SmallInt));
            Region.AxisY:=EnsureRange(Round(Region.AxisY/FScale),Low(SmallInt),High(SmallInt));
          end else begin
            Region.Stops:=Copy(Region.Stops);
            for K:=0 to High(Region.Stops) do Region.Stops[K]:=Round(Region.Stops[K]/FScale);
          end;
          FRegions[J]:=Region; Inc(J);
        end;
        SetLength(FRegions,J);
      finally Draft.Free; end;
    end;
    AddMathFormulaRegions(FRoot,Previous,FFields,Width,Height,True,FRegions);
  finally Covered.Free; SourceIndex.Free; Previous.Free; end;
end;
destructor TParagraphSelection.Destroy;
begin FFieldIndex.Free; FRoot.Free; FFields.Free; inherited Destroy; end;
procedure TParagraphSelection.Normalize(var A,B:Integer);
begin NormalizeMathSelection(FRoot,A,B,FSource); end;
function NearestTextStop(const Region:TDraftRegion; X,Y:Integer):Integer;
var I,Distance,Best,Width:Integer;
begin
  X:=Region.TextPosition(X,Y);
  if Length(Region.Stops)=0 then begin
    Width:=Region.AxisWidth; if Width=0 then Width:=Max(1,Region.Bounds.Width);
    Exit(EnsureRange(Round(X*Double(Region.CharCount)/Width),0,Region.CharCount));
  end;
  Result:=0; Best:=MaxInt;
  for I:=0 to High(Region.Stops) do begin
    Distance:=Abs(X-Region.Stops[I]);
    if Distance<Best then begin Result:=I; Best:=Distance; if Best=0 then Break; end;
  end;
end;
function HitMathField(const Regions:TDraftRegions; Fields:TMathFieldIndex;
  X,Y:Integer; out Hit,Stop:Integer):TMathNode;
var I,Count,Rank,BestRank:Integer; Area,BestArea,Distance,BestDistance:Int64; N,Parent:TMathNode; R:TRect;
begin
  Result:=nil; Hit:=-1; Stop:=0; if Fields=nil then Exit;
  BestDistance:=High(Int64); BestArea:=High(Int64); BestRank:=-1;
  for I:=0 to High(Regions) do begin
    R:=Regions[I].Bounds;
    if (Regions[I].AxisWidth=0) and (Length(Regions[I].Stops)>0) then R.Right:=Max(R.Right,R.Left+Regions[I].Stops[High(Regions[I].Stops)]);
    Distance:=Max(Max(R.Left-X,0),X-R.Right)+4*Int64(Max(Max(R.Top-Y,0),Y-R.Bottom));
    if Distance>BestDistance then Continue;
    N:=Fields.Find(Regions[I].ID); if N=nil then Continue;
    Rank:=Ord(N.Text<>'');
    { A default has visible ink but its source field is still empty. }
    if (Rank=0) and (Distance=0) and (X>R.Left) and (X<R.Right) then begin
      Parent:=MissingOptionalArgument(N);
      if (Parent<>nil) and (Parent.Text<>'') and (Parent.Text<>'\NoValue') then Rank:=1;
    end;
    { A formatting brace has no ink. At a shared edge the caret belongs to
      the styled word, even when a space or comma has a smaller rectangle. }
    if (Distance=0) and (Rank>0) and (N.Kind=mkProse) and
       (Regions[I].AxisWidth=0) and (Length(Regions[I].Stops)>0) and
       ((X=R.Left+Regions[I].Stops[0]) or (X=R.Left+Regions[I].Stops[High(Regions[I].Stops)])) then begin
      Parent:=N.Parent;
      while (Parent<>nil) and (Parent.Kind=mkRow) do Parent:=Parent.Parent;
      if ProseFormatName(Parent)<>'' then Inc(Rank);
    end;
    Area:=Int64(R.Width)*R.Height;
    if (Distance=BestDistance) and ((Rank<BestRank) or ((Rank=BestRank) and (Area>=BestArea))) then Continue;
    Hit:=I; Result:=N; BestDistance:=Distance; BestArea:=Area; BestRank:=Rank;
  end;
  if Result=nil then Exit;
  Count:=UTF8Length(Result.Text); R:=Regions[Hit].Bounds;
  if Result.Kind in [mkProse,mkText] then
    Stop:=EnsureRange(Regions[Hit].FirstChar+NearestTextStop(Regions[Hit],X,Y),0,Count)
  else if (Result.Kind<>mkTextCommand) or (X>=(R.Left+R.Right) div 2) then Stop:=Count;
end;

function TParagraphSelection.HitOffset(X,Y:Integer):Integer;
var Hit,Stop:Integer; N:TMathNode;
begin
  Result:=0; X:=Round(X/Max(0.001,FScale)); Y:=Round(Y/Max(0.001,FScale));
  if FDelimiters.Hit(FRoot,FRegions,X,Y,Result) then Exit;
  N:=HitMathField(FRegions,FFieldIndex,X,Y,Hit,Stop); if N=nil then Exit;
  Result:=FieldByteOffset(N.Text,Stop);
  if (N.Kind in [mkProse,mkText]) and not IsVerbatimField(N) and not IsCodeField(N) then
    while (Result>0) and (Result<Length(N.Text)) and
      (N.Text[Result] in [' ',#9,#10,#13]) and (N.Text[Result+1] in [' ',#9,#10,#13]) do Inc(Result);
  Inc(Result,MathSourceOffset(N));
end;
function TParagraphSelection.Rects(A,B:Integer):TSelectionRects;
var I:Integer;
begin
  Normalize(A,B); Result:=MathSelectionRects(FRoot,FFieldIndex,FRegions,A,B);
  for I:=0 to High(Result) do with Result[I] do begin
    Left:=Round(Left*FScale); Right:=Round(Right*FScale);
    Top:=Round(Top*FScale); Bottom:=Round(Bottom*FScale);
  end;
end;
end.
