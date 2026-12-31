unit TeXTables;
{ SPDX-License-Identifier: GPL-3.0-or-later }
{$mode objfpc}{$H+}
interface
uses Classes, SysUtils, Contnrs, Math, TeXMacros;
const CoveredTableCell=#0;
type
  TTableActionStates=array[0..21] of Boolean;
  TTableSpan=record
    Columns,Rows:Integer;
    Alignment,Width,Vertical,Offset,Content:string;
  end;
  TTableRowOrder=array of Integer;
  TTableRuleStyle=record
    Kind,Width,Trims,Above,Below,Gap,Directives:string;
    Count:Integer;
    Segments:array of Integer;
  end;
  TTableRule=class
    Style:TTableRuleStyle;
    Parts:array of Integer;
    procedure SizeParts(Count:Integer);
  end;
  TTableRow=class
    Cells:TStringList;
    Starts,Borders:array of Integer;
    Leading,Ending:string;
    Start:Integer;
    Section:Integer;
    Caption:Boolean;
    Color,ColorModel,ColorSource:string;
    procedure CopyFormat(Original:TTableRow);
    function ExtraSpace:string;
    constructor Create;
    destructor Destroy; override;
  end;
  TTeXTable=class
  private
    FSpansValid,FOrderedSource:Boolean;
    FOwners:array of array of Integer;
    FRuleDetails:TObjectList;
    function RuleAt(Boundary:Integer; Allocate:Boolean=False):TTableRule;
    function RuleCount(Boundary:Integer):Integer;
    procedure IndexSpans;
    procedure InvalidateSpans(Sender:TObject);
    function NewRow:TTableRow;
    function CellColumnSpec(Row,Col:Integer):string;
  public
    Rows:TObjectList;
    Columns:TStringList;
    Vertical,Horizontal:array of Integer;
    Prefix,Suffix,Environment,WidthSpec,Placement:string;
    BodyStart,BodyEnd:Integer;
    HasFirstHead,HasLastFoot:Boolean;
    SectionRules:array of TTableRuleStyle;
    function RuleStyle(Boundary:Integer):TTableRuleStyle;
    constructor Create;
    destructor Destroy; override;
    function Load(const Source:string):Boolean;
    procedure Initialize(RowCount,ColumnCount:Integer; const Alignment:string; Lines:Boolean);
    function Source(out CellOffset:Integer; Row,Col:Integer):string;
    procedure CellAt(Offset:Integer; out Row,Col:Integer);
    function Edit(Operation:Integer; var Row,Col:Integer):Boolean;
    function ReadColumns(const Spec:string):Boolean;
    function ColumnSpec:string;
    function CellContent(Row,Col:Integer):string;
    function CellSpan(Row,Col:Integer):TTableSpan;
    function CellOwner(var Row,Col:Integer):Boolean;
    function HasSpans:Boolean;
    function CanMerge(TopRow,LeftCol,BottomRow,RightCol:Integer):Boolean;
    function MergeCells(TopRow,LeftCol,BottomRow,RightCol:Integer):Boolean;
    function SplitCell(Row,Col:Integer):Boolean;
    function SubdivideCell(Row,Col,RowCount,ColumnCount:Integer; Borders:Boolean):Boolean;
    function ColumnAlignment(Col:Integer; Row:Integer=-1):string;
    function ColumnBefore(Col:Integer; Row:Integer=-1):string;
    function ColumnAfter(Col:Integer; Row:Integer=-1):string;
    function BoundaryMaterial(Boundary:Integer; out ReplacePadding:Boolean):string;
    function VerticalLine(Row,Boundary:Integer):Integer;
    function HorizontalLine(Boundary,Col:Integer):Integer;
    procedure SetCellBorders(TopRow,LeftCol,BottomRow,RightCol,Side,Count:Integer);
    procedure SetHorizontalStyle(Boundary,Style:Integer);
    function HorizontalStyle(Boundary:Integer):Integer;
    function VisibleSection(Section:Integer):Boolean; inline;
    function VisualRows:TTableRowOrder;
  end;
function ReadTableSpan(const Source:string):TTableSpan;
function TableEnvironment(const Name:string):Boolean;
function FloatEnvironment(const Name:string):Boolean;
function EnvironmentEnd(const Source:string; Start:Integer; const Name:string):Integer;
implementation
function ReadTableSpan(const Source:string):TTableSpan;
var P:Integer; Cmd,Value:string;
begin
  Result:=Default(TTableSpan); Result.Columns:=1; Result.Rows:=1; Result.Content:=Source;
  P:=1; while (P<=Length(Source)) and (Source[P]<=' ') do Inc(P);
  if (P>=Length(Source)) or (Source[P]<>'\') or (Source[P+1]<>'m') then Exit;
  Value:=Source; Cmd:=ReadTeXCommand(Value,P);
  if Cmd='multicolumn' then begin
    Result.Columns:=EnsureRange(StrToIntDef(ReadTeXGroup(Value,P,'{','}'),1),1,100);
    Result.Alignment:=ReadTeXGroup(Value,P,'{','}'); Result.Content:=ReadTeXGroup(Value,P,'{','}');
    Value:=Trim(Result.Content); P:=1; Cmd:=ReadTeXCommand(Value,P);
  end;
  if Cmd='multirow' then begin
    Result.Vertical:=ReadTeXGroup(Value,P,'[',']');
    Result.Rows:=EnsureRange(StrToIntDef(ReadTeXGroup(Value,P,'{','}'),1),-100,100);
    if Result.Rows=0 then Result.Rows:=1;
    ReadTeXGroup(Value,P,'[',']'); Result.Width:=ReadTeXGroup(Value,P,'{','}');
    Result.Offset:=ReadTeXGroup(Value,P,'[',']'); Result.Content:=ReadTeXGroup(Value,P,'{','}');
  end;
end;
function TableEnvironment(const Name:string):Boolean;
begin Result:=(Name='tabular') or (Name='tabular*') or (Name='tabularx') or (Name='longtable'); end;
function FloatEnvironment(const Name:string):Boolean;
begin Result:=(Name='table') or (Name='table*') or (Name='figure') or (Name='figure*') or
  (Name='wrapfigure') or (Name='wraptable'); end;
function EnvironmentEnd(const Source:string; Start:Integer; const Name:string):Integer;
var P,Q,Depth:Integer; Cmd,Env,Ending:string;
begin
  Result:=Length(Source)+1; Cmd:=''; P:=Start; Depth:=0;
  if IsTeXVerbatimEnvironment(Name) then begin
    ReadTeXCommand(Source,P); ReadTeXGroup(Source,P,'{','}');
    Ending:='\end{'+Name+'}'; Q:=Pos(Ending,Copy(Source,P,MaxInt));
    if Q=0 then Exit(Length(Source)+1);
    Exit(P+Q-1);
  end;
  while NextTeXCommand(Source,P,Cmd,@Result) do begin
    if (Cmd<>'begin') and (Cmd<>'end') then Continue;
    Env:=ReadTeXGroup(Source,P,'{','}');
    if Env<>Name then Continue;
    if Cmd='begin' then Inc(Depth) else begin Dec(Depth); if Depth=0 then Exit; end;
  end;
  Result:=Length(Source)+1;
end;
procedure TTableRule.SizeParts(Count:Integer);
var Old:Integer;
begin
  Old:=Length(Parts); SetLength(Parts,Count);
  if Count>Old then FillDWord(Parts[Old],Count-Old,$FFFFFFFF);
end;
procedure TTableRow.CopyFormat(Original:TTableRow);
begin
  Color:=Original.Color; ColorModel:=Original.ColorModel; ColorSource:=Original.ColorSource;
  Section:=Original.Section; Ending:=Original.Ending;
end;
function TTableRow.ExtraSpace:string;
var P:Integer;
begin
  P:=Pos('[',Ending);
  if P=0 then Exit('');
  Result:=ReadTeXGroup(Ending,P,'[',']');
end;
constructor TTableRow.Create;
begin inherited Create; Cells:=TStringList.Create; end;
destructor TTableRow.Destroy;
begin Cells.Free; inherited Destroy; end;
constructor TTeXTable.Create;
begin
  inherited Create; Rows:=TObjectList.Create(True); Columns:=TStringList.Create;
  FRuleDetails:=TObjectList.Create(True); Columns.OnChange:=@InvalidateSpans; Environment:='tabular';
end;
destructor TTeXTable.Destroy;
begin FRuleDetails.Free; Columns.Free; Rows.Free; inherited Destroy; end;
function TTeXTable.RuleAt(Boundary:Integer; Allocate:Boolean):TTableRule;
begin
  Result:=nil;
  if (Boundary<0) or (Boundary>Rows.Count) then Exit;
  if Boundary<FRuleDetails.Count then Result:=TTableRule(FRuleDetails[Boundary]);
  if (Result=nil) and Allocate then begin
    if Boundary>=FRuleDetails.Count then FRuleDetails.Count:=Boundary+1;
    Result:=TTableRule.Create; FRuleDetails[Boundary]:=Result;
  end;
end;
function TTeXTable.RuleStyle(Boundary:Integer):TTableRuleStyle;
var Rule:TTableRule;
begin
  Rule:=RuleAt(Boundary);
  if Rule=nil then Result:=Default(TTableRuleStyle) else Result:=Rule.Style;
  if (Result.Kind<>'') and (RuleCount(Boundary)=0) then Result.Kind:='';
end;
const
  MaxTableCells=1024*1024;
  MaxColumns=4096;
function TTeXTable.ReadColumns(const Spec:string):Boolean;
var Pending:string; Remaining:Int64;
  function Append(const Part:string; Depth:Integer):Boolean;
  var P,A,I:Integer; N:Int64; C:Char; Value:string;
  begin
    { A nested repetition can expand to millions of columns.
      Keep the original source available when the layout exceeds the budget. }
    Result:=False; Dec(Remaining,Length(Part)+1);
    if (Depth>64) or (Remaining<0) then Exit;
    P:=1;
    while P<=Length(Part) do begin
      A:=P; C:=Part[P]; Inc(P);
      case C of
        '|':Inc(Vertical[Columns.Count]);
        'l','c','r','p','m','b','X':begin
          if Columns.Count>=MaxColumns then Exit;
          if C in ['p','m','b'] then ReadTeXGroup(Part,P,'{','}');
          Columns.Add(Pending+Copy(Part,A,P-A)); Pending:='';
          if Length(Vertical)<=Columns.Count then SetLength(Vertical,2*Length(Vertical));
        end;
        '*':begin
          N:=StrToInt64Def(Trim(ReadTeXArgument(Part,P)),1);
          Value:=ReadTeXArgument(Part,P);
          if N>MaxColumns then Exit;
          if N>0 then for I:=1 to Integer(N) do if not Append(Value,Depth+1) then Exit;
        end;
        '@','!','>','<':begin
          ReadTeXGroup(Part,P,'{','}'); Value:=Copy(Part,A,P-A);
          if (C='<') and (Columns.Count>0) then Columns[Columns.Count-1]:=Columns[Columns.Count-1]+Value
          else Pending:=Pending+Value;
        end;
        '%':P:=TeXLineEnd(Part,P);
        '\':begin Dec(P); ReadTeXCommand(Part,P); end;
      end;
    end;
    Result:=True;
  end;
begin
  Columns.Clear; Vertical:=nil; SetLength(Vertical,1); Pending:='';
  Remaining:=Length(Spec)+1024*1024;
  Result:=Append(Spec,0);
  if not Result then begin Columns.Clear; Vertical:=nil; Pending:=''; end;
  if Columns.Count=0 then Columns.Add('l');
  SetLength(Vertical,Columns.Count+1);
  if Pending<>'' then Columns[Columns.Count-1]:=Columns[Columns.Count-1]+Pending;
end;
function ColumnPart(const Spec:string; Part:Char):string;
var P,A:Integer; C:Char; Value:string;
begin
  Result:=''; P:=1;
  while P<=Length(Spec) do begin
    C:=Spec[P]; A:=P; Inc(P);
    if C in ['>','<','@','!'] then begin
      Value:=ReadTeXGroup(Spec,P,'{','}'); if C=Part then Result:=Result+Value;
    end else if C in ['l','c','r','p','m','b','X'] then begin
      if C in ['p','m','b'] then ReadTeXGroup(Spec,P,'{','}');
      if Part='a' then Exit(Copy(Spec,A,P-A));
    end;
  end;
end;
function WithoutColumnRules(const Spec:string):string;
var P,A,Depth:Integer;
begin
  Result:=''; P:=1; Depth:=0;
  while P<=Length(Spec) do begin
    A:=P;
    if Spec[P]='\' then begin ReadTeXCommand(Spec,P); Result:=Result+Copy(Spec,A,P-A); Continue; end;
    if Spec[P]='{' then Inc(Depth) else if Spec[P]='}' then Dec(Depth);
    if (Spec[P]<>'|') or (Depth<>0) then Result:=Result+Spec[P];
    Inc(P);
  end;
end;
function TTeXTable.CellColumnSpec(Row,Col:Integer):string;
var Cells:TStringList;
begin
  if (Row>=0) and (Row<Rows.Count) then begin
    Cells:=TTableRow(Rows[Row]).Cells;
    if (Col>=0) and (Col<Cells.Count) and (Pos('\multicolumn',Cells[Col])>0) then begin
      Result:=ReadTableSpan(Cells[Col]).Alignment;
      if Result<>'' then Exit;
    end;
  end;
  Result:=Columns[Col];
end;
function TTeXTable.ColumnAlignment(Col:Integer; Row:Integer):string;
begin Result:=ColumnPart(CellColumnSpec(Row,Col),'a'); if Result='' then Result:='l'; end;
function TTeXTable.ColumnBefore(Col:Integer; Row:Integer):string;
begin Result:=ColumnPart(CellColumnSpec(Row,Col),'>'); end;
function TTeXTable.ColumnAfter(Col:Integer; Row:Integer):string;
begin Result:=ColumnPart(CellColumnSpec(Row,Col),'<'); end;
function TTeXTable.BoundaryMaterial(Boundary:Integer; out ReplacePadding:Boolean):string;
  procedure Inspect(const Spec:string; Following:Boolean);
  var P:Integer; Value:string; C:Char; Passed:Boolean;
  begin
    P:=1; Passed:=False;
    while P<=Length(Spec) do begin
      C:=Spec[P]; Inc(P);
      case C of
        '>','<','@','!':begin
          Value:=ReadTeXGroup(Spec,P,'{','}');
          if (Passed=Following) and (C in ['@','!']) then begin
            Result:=Result+Value; ReplacePadding:=ReplacePadding or (C='@');
          end;
        end;
        'l','c','r','p','m','b','X':begin
          if not Following then Exit;
          Passed:=True;
          if C in ['p','m','b'] then ReadTeXGroup(Spec,P,'{','}');
        end;
      end;
    end;
  end;
begin
  Result:=''; ReplacePadding:=False;
  if (Boundary<0) or (Boundary>Columns.Count) then Exit;
  if Boundary>0 then Inspect(Columns[Boundary-1],True);
  if Boundary<Columns.Count then Inspect(Columns[Boundary],False);
end;
procedure TTeXTable.InvalidateSpans(Sender:TObject);
begin FSpansValid:=False; FOrderedSource:=False; FOwners:=nil; end;
function TTeXTable.NewRow:TTableRow;
begin Result:=TTableRow.Create; Result.Cells.OnChange:=@InvalidateSpans; InvalidateSpans(nil); end;
function TTeXTable.ColumnSpec:string;
var I,J:Integer;
begin
  Result:=''; for I:=0 to Columns.Count do begin
    if I<Length(Vertical) then for J:=1 to Vertical[I] do Result:=Result+'|';
    if I<Columns.Count then Result:=Result+Columns[I];
  end;
end;
function TTeXTable.Load(const Source:string):Boolean;
var P,Q,A,Depth,EnvDepth,I,N,Count,Rules,J,K,L,R,SectionStart:Integer; Cmd,Spec,Cell,Value:string; Row,OtherRow:TTableRow; Closed:Boolean;
  procedure AddCell(Finish:Integer);
  var K,J:Integer; Span:TTableSpan;
  begin
    K:=Row.Cells.Add(Copy(Source,A,Finish-A)); Span:=ReadTableSpan(Row.Cells[K]);
    if K+Span.Columns>Length(Row.Starts) then SetLength(Row.Starts,K+Span.Columns);
    Row.Starts[K]:=A-1;
    for J:=2 to Span.Columns do begin
      K:=Row.Cells.Add(CoveredTableCell); Row.Starts[K]:=Finish-1;
    end;
    if Row.Cells.Count=Span.Columns then begin K:=1; Row.Caption:=ReadTeXCommand(Trim(Row.Cells[0]),K)='caption'; end;
  end;
  procedure ReadRule;
  var Rule:TTableRule; J:Integer;
  begin
    Rule:=RuleAt(N,True);
    with Rule.Style do begin
      if Cmd='addlinespace' then begin
        Gap:=ReadTeXGroup(Source,Q,'[',']'); if Gap='' then Gap:='0.5em'; Exit;
      end;
      if Cmd<>'cline' then begin
        Kind:=Cmd;
        if Cmd='specialrule' then begin
          Width:=ReadTeXGroup(Source,Q,'{','}');
          Above:=ReadTeXGroup(Source,Q,'{','}'); Below:=ReadTeXGroup(Source,Q,'{','}');
        end else begin
          Width:=ReadTeXGroup(Source,Q,'[',']');
          if Cmd='cmidrule' then Trims:=ReadTeXGroup(Source,Q,'(',')');
        end;
      end;
    end;
    if (Cmd<>'cline') and (Cmd<>'cmidrule') then begin Inc(Rules); Exit; end;
    Value:=ReadTeXGroup(Source,Q,'{','}'); K:=Pos('-',Value);
    L:=Max(1,StrToIntDef(Copy(Value,1,K-1),1));
    R:=EnsureRange(StrToIntDef(Copy(Value,K+1,MaxInt),Columns.Count),0,Columns.Count);
    Rule.SizeParts(Columns.Count);
    for J:=L-1 to R-1 do Rule.Parts[J]:=Max(0,Rule.Parts[J])+1;
  end;
  procedure BeginRow;
  var BeginAt,J,Section,CommandStart:Integer; Rule:TTableRule;
  begin
    Row:=NewRow; Row.Start:=P-1; BeginAt:=P; Rules:=0; N:=Rows.Count;
    while P<BodyEnd do begin
      Q:=P; SkipTeXSpace(Source,Q); CommandStart:=Q; Cmd:=ReadTeXCommand(Source,Q);
      case Cmd of
        'hline':Inc(Rules);
        'rowcolor':begin
          Row.ColorModel:=ReadTeXGroup(Source,Q,'[',']'); Row.Color:=ReadTeXGroup(Source,Q,'{','}');
          ReadTeXGroup(Source,Q,'[',']'); ReadTeXGroup(Source,Q,'[',']');
          Row.ColorSource:=Trim(Copy(Source,CommandStart,Q-CommandStart));
        end;
        'addlinespace','toprule','midrule','bottomrule','specialrule','cmidrule','cline':ReadRule;
        'endfirsthead','endhead','endfoot','endlastfoot':begin
          if Environment<>'longtable' then Break;
          case Cmd of 'endfirsthead':Section:=1; 'endhead':Section:=2; 'endfoot':Section:=3; else Section:=4; end;
          for J:=SectionStart to Rows.Count-1 do TTableRow(Rows[J]).Section:=Section;
          SectionStart:=Rows.Count; Rule:=RuleAt(N,True);
          { Commands before a section marker belong to its closing rule.
            A following rule on the same input line starts the next section. }
          SectionRules[Section]:=Rule.Style;
          SectionRules[Section].Count:=Rules;
          SectionRules[Section].Segments:=Rule.Parts;
          Rules:=0; Rule.Parts:=nil;
          Rule.Style:=Default(TTableRuleStyle);
          Rule.Style.Directives:=Trim(Copy(Source,BeginAt,Q-BeginAt))+LineEnding;
          if Section=1 then HasFirstHead:=True else if Section=4 then HasLastFoot:=True;
        end;
        else Break;
      end;
      P:=Q;
    end;
    Row.Leading:=Copy(Source,BeginAt,P-BeginAt);
    if N>=Length(Horizontal) then SetLength(Horizontal,2*N+16);
    Horizontal[N]:=Rules;
    Rule:=RuleAt(N);
    if (Rule<>nil) and (Rules>0) then
      for J:=0 to High(Rule.Parts) do if Rule.Parts[J]>=0 then Inc(Rule.Parts[J],Rules);
    A:=P;
    if A<BodyEnd then begin Row.Cells.Capacity:=Columns.Count; SetLength(Row.Starts,Columns.Count); end;
  end;
begin
  InvalidateSpans(nil); Rows.Clear; FRuleDetails.Clear; Horizontal:=nil; Result:=False; P:=1;
  SectionRules:=nil; SectionStart:=0; HasFirstHead:=False; HasLastFoot:=False;
  if ReadTeXCommand(Source,P)<>'begin' then Exit;
  Environment:=ReadTeXGroup(Source,P,'{','}'); if not TableEnvironment(Environment) then Exit;
  if Environment='longtable' then SetLength(SectionRules,5);
  WidthSpec:=''; if (Environment='tabular*') or (Environment='tabularx') then WidthSpec:=ReadTeXGroup(Source,P,'{','}');
  Placement:=Trim(ReadTeXGroup(Source,P,'[',']'));
  SkipTeXSpace(Source,P); if (P>Length(Source)) or (Source[P]<>'{') then Exit;
  Spec:=ReadTeXGroup(Source,P,'{','}',False,@Closed);
  if not Closed or not ReadColumns(Spec) then Exit;
  Count:=Columns.Count;
  Prefix:=Copy(Source,1,P-1); BodyStart:=P-1; BodyEnd:=EnvironmentEnd(Source,1,Environment);
  Suffix:=Copy(Source,BodyEnd,MaxInt); Depth:=0; EnvDepth:=0; BeginRow;
  try
    while P<BodyEnd do begin
      if Source[P]='%' then begin P:=TeXLineEnd(Source,P,BodyEnd-1); Continue; end;
      if Source[P]='\' then begin
        Q:=P; if SkipTeXLiteral(Source,P) then Continue;
        Cmd:=ReadTeXCommand(Source,P);
        if (Cmd='begin') or (Cmd='end') then begin ReadTeXGroup(Source,P,'{','}'); if Cmd='begin' then Inc(EnvDepth) else EnvDepth:=Max(0,EnvDepth-1); end
        else if (Depth=0) and (EnvDepth=0) and
          ((Cmd='\') or (Cmd='tabularnewline') or (Cmd='cr') or (Cmd='crcr')) then begin
          AddCell(Q);
          if (Cmd='\') or (Cmd='tabularnewline') then begin
            if (P<BodyEnd) and (Source[P]='*') then Inc(P);
            I:=P; SkipTeXSpace(Source,I); if (I<BodyEnd) and (Source[I]='[') then begin ReadTeXGroup(Source,I,'[',']'); P:=I; end;
          end;
          Row.Ending:=Copy(Source,Q,P-Q); Rows.Add(Row); Row:=nil;
          Count:=Max(Count,TTableRow(Rows.Last).Cells.Count);
          { Include per-row storage even when columns are missing. }
          if (Count>MaxColumns) or (Int64(Rows.Count)*Max(16,Count)>MaxTableCells) then Exit;
          BeginRow;
        end;
        Continue;
      end;
      if Source[P]='{' then Inc(Depth)
      else if Source[P]='}' then Depth:=Max(0,Depth-1)
      else if (Source[P]='&') and (Depth=0) and (EnvDepth=0) then begin AddCell(P); if Row.Cells.Count>=MaxColumns then Exit; A:=P+1; end;
      Inc(P);
    end;
    { A partial rule, row option or color must not absorb the closing tag. }
    if P>BodyEnd then Exit;
    if (Row.Cells.Count>0) or (Trim(Copy(Source,A,BodyEnd-A))<>'') or (Rows.Count=0) then begin
      AddCell(BodyEnd); Count:=Max(Count,Row.Cells.Count);
      Rows.Add(Row); Row:=nil;
    end else Suffix:=Row.Leading+Copy(Source,A,BodyEnd-A)+Suffix;
    if (Count>MaxColumns) or (Int64(Rows.Count)*Max(16,Count)>MaxTableCells) then Exit;
    SetLength(Horizontal,Rows.Count+1); SetLength(Vertical,Count+1);
    while Columns.Count<Count do Columns.Add('l');
    for I:=0 to Rows.Count-1 do begin
      OtherRow:=TTableRow(Rows[I]);
      for J:=0 to OtherRow.Cells.Count-1 do begin
        Cell:=OtherRow.Cells[J]; Q:=1; SkipTeXSpace(Cell,Q);
        if ReadTeXCommand(Cell,Q)<>'multicolumn' then Continue;
        Count:=EnsureRange(StrToIntDef(ReadTeXGroup(Cell,Q,'{','}'),1),1,Columns.Count-J); Spec:=ReadTeXGroup(Cell,Q,'{','}');
        if Length(OtherRow.Borders)=0 then OtherRow.Borders:=Copy(Vertical);
        L:=0; R:=0; K:=1; while (K<=Length(Spec)) and (Spec[K]='|') do begin Inc(L); Inc(K); end;
        K:=Length(Spec); while (K>0) and (Spec[K]='|') do begin Inc(R); Dec(K); end;
        if J<Length(OtherRow.Borders) then OtherRow.Borders[J]:=L;
        for K:=J+1 to J+Count-1 do OtherRow.Borders[K]:=0;
        if J+Count<Length(OtherRow.Borders) then OtherRow.Borders[J+Count]:=R;
      end;
    end;
    FOrderedSource:=True; Result:=True;
  finally Row.Free; end;
end;
function TTeXTable.VisibleSection(Section:Integer):Boolean;
begin
  Result:=((Section<>2) or not HasFirstHead) and ((Section<>3) or not HasLastFoot);
end;
function TTeXTable.VisualRows:TTableRowOrder;
const Position:array[0..4] of Integer=(1,0,0,2,2);
var I,N,Pass,Section:Integer;
begin
  Result:=nil; SetLength(Result,Rows.Count);
  if Environment<>'longtable' then begin
    for I:=0 to High(Result) do Result[I]:=I;
    Exit;
  end;
  N:=0;
  for Pass:=0 to 2 do for I:=0 to Rows.Count-1 do begin
    Section:=TTableRow(Rows[I]).Section;
    if (Position[Section]<>Pass) or not VisibleSection(Section) then Continue;
    Result[N]:=I; Inc(N);
  end;
  SetLength(Result,N);
end;
procedure TTeXTable.Initialize(RowCount,ColumnCount:Integer; const Alignment:string; Lines:Boolean);
var I,J:Integer; Row:TTableRow;
begin
  InvalidateSpans(nil); Rows.Clear; Columns.Clear; FRuleDetails.Clear;
  SectionRules:=nil; HasFirstHead:=False; HasLastFoot:=False; Environment:='tabular'; WidthSpec:=''; Placement:='';
  RowCount:=EnsureRange(RowCount,1,100); ColumnCount:=EnsureRange(ColumnCount,1,100);
  SetLength(Vertical,ColumnCount+1); SetLength(Horizontal,RowCount+1);
  for I:=0 to ColumnCount do Vertical[I]:=Ord(Lines);
  for I:=1 to ColumnCount do Columns.Add(Alignment);
  for I:=0 to RowCount-1 do begin
    Row:=NewRow; for J:=1 to ColumnCount do Row.Cells.Add(' '); Rows.Add(Row); Horizontal[I]:=Ord(Lines);
  end;
  Horizontal[RowCount]:=Ord(Lines); Prefix:='\begin{tabular}{'+ColumnSpec+'}'; Suffix:='\end{tabular}';
end;
function TTeXTable.RuleCount(Boundary:Integer):Integer;
var Col:Integer; Rule:TTableRule;
begin
  Result:=0; if (Boundary<0) or (Boundary>=Length(Horizontal)) then Exit;
  Rule:=RuleAt(Boundary);
  if (Rule=nil) or (Length(Rule.Parts)=0) then Exit(Horizontal[Boundary]);
  if Length(Rule.Parts)<Columns.Count then Result:=Horizontal[Boundary];
  for Col:=0 to High(Rule.Parts) do
    if Rule.Parts[Col]<0 then Result:=Max(Result,Horizontal[Boundary])
    else Result:=Max(Result,Rule.Parts[Col]);
end;
function TTeXTable.HorizontalStyle(Boundary:Integer):Integer;
var Rule:TTableRule;
begin
  Result:=RuleCount(Boundary); if Result=0 then Exit;
  Rule:=RuleAt(Boundary); if Rule=nil then Exit;
  case Rule.Style.Kind of
    'toprule':Result:=3; 'midrule','specialrule':Result:=4; 'bottomrule':Result:=5; 'cmidrule':Result:=6;
  end;
end;
procedure TTeXTable.SetHorizontalStyle(Boundary,Style:Integer);
const Kinds:array[0..6] of string=('','','','toprule','midrule','bottomrule','cmidrule');
var Rule:TTableRule;
begin
  if (Boundary<0) or (Boundary>=Length(Horizontal)) then Exit;
  Style:=EnsureRange(Style,0,6);
  if Style>=3 then Horizontal[Boundary]:=1 else Horizontal[Boundary]:=Style;
  Rule:=RuleAt(Boundary,Style>=3); if Rule=nil then Exit;
  Rule.Parts:=nil;
  with Rule.Style do begin Kind:=Kinds[Style]; Width:=''; Trims:=''; Above:=''; Below:=''; end;
end;
procedure TTeXTable.CellAt(Offset:Integer; out Row,Col:Integer);
var I,J,L,H,Mid,Distance,Best:Integer; R:TTableRow;
begin
  Row:=0; Col:=0; Best:=MaxInt; L:=0; H:=Rows.Count-1;
  if FOrderedSource then begin
    Offset:=EnsureRange(Offset,0,BodyEnd);
    while L<H do begin
      Mid:=(L+H+1) div 2;
      if TTableRow(Rows[Mid]).Start<=Offset then L:=Mid else H:=Mid-1;
    end;
    { A gap or a rule can be closer to the cell in the adjacent row. }
    L:=Max(0,L-1); H:=Min(Rows.Count-1,H+1);
  end;
  for I:=L to H do begin
    R:=TTableRow(Rows[I]);
    for J:=0 to Min(Length(R.Starts),R.Cells.Count)-1 do begin
      if R.Cells[J]=CoveredTableCell then Continue;
      Distance:=Max(R.Starts[J]-Offset,Max(Offset-R.Starts[J]-Length(R.Cells[J]),0));
      if Distance<Best then begin Best:=Distance; Row:=I; Col:=J; end;
      if FOrderedSource and (R.Starts[J]>=Offset) then Break;
    end;
    if Best=0 then Break;
  end;
  CellOwner(Row,Col);
end;
function TTeXTable.CellSpan(Row,Col:Integer):TTableSpan;
begin
  if (Row<0) or (Row>=Rows.Count) or (Col<0) or (Col>=TTableRow(Rows[Row]).Cells.Count) then
    Result:=ReadTableSpan('')
  else Result:=ReadTableSpan(TTableRow(Rows[Row]).Cells[Col]);
end;
function TTeXTable.CellContent(Row,Col:Integer):string;
begin Result:=CellSpan(Row,Col).Content; if Result=CoveredTableCell then Result:=''; end;
procedure TTeXTable.IndexSpans;
var R,C,I,J,First,Last,Width:Integer; Span:TTableSpan; Cells:TStringList;
begin
  { A positive entry is the one-based index of the owning cell.
    Ordinary tables and unmerged rows allocate no owner entries. }
  Width:=Columns.Count; FOwners:=nil;
  for R:=0 to Rows.Count-1 do begin
    Cells:=TTableRow(Rows[R]).Cells;
    for C:=0 to Min(Width,Cells.Count)-1 do begin
      if Pos('\multi',Cells[C])=0 then Continue;
      Span:=ReadTableSpan(Cells[C]);
      if (Span.Columns=1) and (Abs(Span.Rows)=1) then Continue;
      First:=R; Last:=R+Span.Rows-1;
      if Span.Rows<0 then begin First:=R+Span.Rows+1; Last:=R; end;
      if Length(FOwners)=0 then SetLength(FOwners,Rows.Count);
      for I:=Max(0,First) to Min(Rows.Count-1,Last) do begin
        if Length(FOwners[I])=0 then SetLength(FOwners[I],Width);
        for J:=C to Min(Width,C+Span.Columns)-1 do begin
          if (FOwners[I][J]>0) or ((I=R) and (J=C)) then Continue;
          { A nonempty cell can belong to its own row's multicolumn only. }
          if (I<>R) and ((FOwners[I][J]<0) or (Trim(CellContent(I,J))<>'')) then
            FOwners[I][J]:=-1
          else FOwners[I][J]:=1+R*Width+C;
        end;
      end;
    end;
  end;
  FSpansValid:=True;
end;
function TTeXTable.HasSpans:Boolean;
begin
  if not FSpansValid then IndexSpans;
  Result:=Length(FOwners)<>0;
end;
function TTeXTable.CellOwner(var Row,Col:Integer):Boolean;
var Owner:Integer;
begin
  Result:=False;
  if not FSpansValid then IndexSpans;
  if (Row<0) or (Row>=Length(FOwners)) or (Col<0) or (Col>=Length(FOwners[Row])) then Exit;
  Owner:=FOwners[Row][Col]-1; if Owner<0 then Exit;
  Row:=Owner div Columns.Count; Col:=Owner mod Columns.Count; Result:=True;
end;
function TTeXTable.CanMerge(TopRow,LeftCol,BottomRow,RightCol:Integer):Boolean;
var R,C,A,B:Integer; Span:TTableSpan; Merged:Boolean;
begin
  Result:=False;
  if (TopRow<0) or (LeftCol<0) or (BottomRow>=Rows.Count) or (RightCol>=Columns.Count) or
    (TopRow>BottomRow) or (LeftCol>RightCol) or ((TopRow=BottomRow) and (LeftCol=RightCol)) then Exit;
  Merged:=HasSpans;
  for R:=TopRow to BottomRow do begin
    if TTableRow(Rows[R]).Caption then Exit;
    if not Merged then Continue;
    for C:=LeftCol to RightCol do begin
      A:=R; B:=C; CellOwner(A,B); Span:=CellSpan(A,B);
      if (A<TopRow) or (B<LeftCol) or (A+Max(1,Span.Rows)-1>BottomRow) or
        (A+Min(0,Span.Rows+1)<TopRow) or (B+Span.Columns-1>RightCol) then Exit;
    end;
  end;
  Result:=True;
end;
function TTeXTable.MergeCells(TopRow,LeftCol,BottomRow,RightCol:Integer):Boolean;
var R,C,A,B:Integer; Content,Spec,Value:string; Row:TTableRow;
begin
  if not CanMerge(TopRow,LeftCol,BottomRow,RightCol) then Exit(False);
  Content:='';
  for R:=TopRow to BottomRow do
    for C:=LeftCol to RightCol do begin
      A:=R; B:=C; if CellOwner(A,B) then Continue;
      Value:=Trim(CellContent(R,C)); if Value='' then Continue;
      if Content<>'' then Content:=Content+' ';
      Content:=Content+Value;
    end;
  Spec:=StringOfChar('|',VerticalLine(TopRow,LeftCol))+ColumnAlignment(LeftCol)+StringOfChar('|',VerticalLine(TopRow,RightCol+1));
  if BottomRow>TopRow then Content:='\multirow{'+IntToStr(BottomRow-TopRow+1)+'}{*}{'+Content+'}';
  for R:=TopRow to BottomRow do begin
    Row:=TTableRow(Rows[R]); Value:=''; if R=TopRow then Value:=Content;
    while Row.Cells.Count<Columns.Count do Row.Cells.Add('');
    if RightCol>LeftCol then Value:='\multicolumn{'+IntToStr(RightCol-LeftCol+1)+'}{'+Spec+'}{'+Value+'}';
    Row.Cells[LeftCol]:=Value;
    for C:=LeftCol+1 to RightCol do Row.Cells[C]:=CoveredTableCell;
    if R<BottomRow then SetCellBorders(R,LeftCol,R,RightCol,1,0);
  end;
  Result:=True;
end;
function TTeXTable.SplitCell(Row,Col:Integer):Boolean;
var R,C,Top,Bottom:Integer; Span:TTableSpan; Item:TTableRow;
begin
  CellOwner(Row,Col); Span:=CellSpan(Row,Col);
  Result:=(Span.Columns>1) or (Abs(Span.Rows)>1); if not Result then Exit;
  Top:=Row; Bottom:=Row+Span.Rows-1;
  if Span.Rows<0 then begin Top:=Row+Span.Rows+1; Bottom:=Row; end;
  for R:=Max(0,Top) to Min(Rows.Count-1,Bottom) do begin
    Item:=TTableRow(Rows[R]);
    for C:=Col to Min(Columns.Count-1,Col+Span.Columns-1) do begin
      while Item.Cells.Count<=C do Item.Cells.Add('');
      if (R=Row) and (C=Col) then Item.Cells[C]:=Span.Content
      else if (Item.Cells[C]=CoveredTableCell) or (Trim(CellContent(R,C))='') then Item.Cells[C]:='';
    end;
  end;
end;
function TTeXTable.SubdivideCell(Row,Col,RowCount,ColumnCount:Integer; Borders:Boolean):Boolean;
var Target,Span:TTableSpan; Model:TTeXTable; R,C,I,J,K,Top,Bottom,OwnerR,OwnerC,RF,CF,NR,NC,Offset:Integer;
    RM,CM:array of Integer; Item,Old:TTableRow; Detail,Original:TTableRule; Code,Spec,Content:string;
  function Factor(A,B:Integer):Integer;
  var X,Y,T:Integer;
  begin X:=A; Y:=B; while Y<>0 do begin T:=X mod Y; X:=Y; Y:=T; end; Result:=B div X; end;
  procedure Put(AtRow,AtCol,Height,Width:Integer; const Value,Alignment,Vertical,BoxWidth:string);
  var RR,CC:Integer; Text,Body,Position,Dimension:string;
  begin
    Body:=Value;
    if Height>1 then begin
      Position:=''; if Vertical<>'' then Position:='['+Vertical+']'; Dimension:=BoxWidth; if Dimension='' then Dimension:='*';
      Body:='\multirow'+Position+'{'+IntToStr(Height)+'}{'+Dimension+'}{'+Body+'}';
    end;
    for RR:=AtRow to AtRow+Height-1 do begin
      Text:=''; if RR=AtRow then Text:=Body;
      if Width>1 then Text:='\multicolumn{'+IntToStr(Width)+'}{'+Alignment+'}{'+Text+'}';
      TTableRow(Model.Rows[RR]).Cells[AtCol]:=Text;
      for CC:=AtCol+1 to AtCol+Width-1 do TTableRow(Model.Rows[RR]).Cells[CC]:=CoveredTableCell;
    end;
  end;
begin
  Result:=False;
  if (Row<0) or (Row>=Rows.Count) or (Col<0) or (Col>=Columns.Count) or
    (RowCount<1) or (ColumnCount<1) or (RowCount>20) or (ColumnCount>20) or (RowCount*ColumnCount=1) then Exit;
  CellOwner(Row,Col); if TTableRow(Rows[Row]).Caption then Exit;
  Target:=CellSpan(Row,Col); Top:=Min(Row,Row+Target.Rows+1); Bottom:=Max(Row,Row+Target.Rows-1);
  if Target.Rows>0 then begin Top:=Row; Bottom:=Row+Target.Rows-1; end;
  if (Top<0) or (Bottom>=Rows.Count) or (Col+Target.Columns>Columns.Count) then Exit;
  for R:=Top to Bottom do if TTableRow(Rows[R]).Caption then Exit;
  RF:=Factor(Abs(Target.Rows),RowCount); CF:=Factor(Target.Columns,ColumnCount);
  NR:=Rows.Count+(Bottom-Top+1)*(RF-1); NC:=Columns.Count+Target.Columns*(CF-1);
  if (NR>100) or (NC>100) then Exit;
  SetLength(RM,Rows.Count+1); SetLength(CM,Columns.Count+1);
  for R:=0 to Rows.Count-1 do RM[R+1]:=RM[R]+1+Ord((R>=Top) and (R<=Bottom))*(RF-1);
  for C:=0 to Columns.Count-1 do CM[C+1]:=CM[C]+1+Ord((C>=Col) and (C<Col+Target.Columns))*(CF-1);
  Model:=TTeXTable.Create;
  try
    Model.Initialize(NR,NC,'l',False); Model.Prefix:=Prefix; Model.Suffix:=Suffix; Model.Environment:=Environment;
    Model.WidthSpec:=WidthSpec;
    Model.HasFirstHead:=HasFirstHead; Model.HasLastFoot:=HasLastFoot;
    for C:=0 to Columns.Count-1 do for J:=CM[C] to CM[C+1]-1 do Model.Columns[J]:=Columns[C];
    for C:=0 to Columns.Count do if C<Length(Vertical) then Model.Vertical[CM[C]]:=Vertical[C];
    for R:=0 to Rows.Count do begin
      Model.Horizontal[RM[R]]:=Horizontal[R];
      Original:=RuleAt(R); if Original=nil then Continue;
      Detail:=Model.RuleAt(RM[R],True); Detail.Style:=Original.Style;
      if Length(Original.Parts)>0 then begin
        Detail.SizeParts(NC);
        for C:=0 to Columns.Count-1 do for J:=CM[C] to CM[C+1]-1 do Detail.Parts[J]:=HorizontalLine(R,C);
      end;
    end;
    for R:=0 to Rows.Count-1 do begin
      Old:=TTableRow(Rows[R]);
      for I:=RM[R] to RM[R+1]-1 do begin
        Item:=TTableRow(Model.Rows[I]); Item.CopyFormat(Old); Item.Caption:=Old.Caption;
        if I=RM[R] then Item.Leading:=Old.Leading;
        if I<>RM[R+1]-1 then Item.Ending:='';
        SetLength(Item.Borders,NC+1);
        for C:=0 to Columns.Count do Item.Borders[CM[C]]:=VerticalLine(R,C);
      end;
      if Old.Caption then begin TTableRow(Model.Rows[RM[R]]).Cells[0]:=Old.Cells[0]; Continue; end;
      for C:=0 to Columns.Count-1 do begin
        OwnerR:=R; OwnerC:=C; if CellOwner(OwnerR,OwnerC) then Continue;
        if (R=Row) and (C=Col) then Continue;
        Span:=CellSpan(R,C); I:=R; K:=R+Span.Rows-1;
        if Span.Rows<0 then begin I:=R+Span.Rows+1; K:=R; end;
        if (I<0) or (K>=Rows.Count) or (C+Span.Columns>Columns.Count) then Exit;
        Spec:=CellColumnSpec(R,C);
        Put(RM[I],CM[C],RM[K+1]-RM[I],CM[C+Span.Columns]-CM[C],Span.Content,Spec,Span.Vertical,Span.Width);
      end;
    end;
    Spec:=CellColumnSpec(Row,Col); Content:=Target.Content;
    NR:=(RM[Bottom+1]-RM[Top]) div RowCount; NC:=(CM[Col+Target.Columns]-CM[Col]) div ColumnCount;
    for R:=0 to RowCount-1 do for C:=0 to ColumnCount-1 do begin
      I:=RM[Top]+R*NR; J:=CM[Col]+C*NC;
      Put(I,J,NR,NC,Content,Spec,Target.Vertical,Target.Width); Content:='';
      if Borders then for K:=0 to 3 do Model.SetCellBorders(I,J,I+NR-1,J+NC-1,K,1);
    end;
    Code:=Model.Source(Offset,RM[Top],CM[Col]); Result:=Load(Code);
  finally Model.Free; end;
end;
function TTeXTable.VerticalLine(Row,Boundary:Integer):Integer;
var R:TTableRow;
begin
  Result:=0; if (Boundary>=0) and (Boundary<Length(Vertical)) then Result:=Vertical[Boundary];
  if (Row<0) or (Row>=Rows.Count) then Exit; R:=TTableRow(Rows[Row]);
  if (Boundary>=0) and (Boundary<Length(R.Borders)) then Result:=R.Borders[Boundary];
end;
function TTeXTable.HorizontalLine(Boundary,Col:Integer):Integer;
var Rule:TTableRule;
begin
  if (Boundary<0) or (Boundary>=Length(Horizontal)) then Exit(0);
  Result:=Horizontal[Boundary]; Rule:=RuleAt(Boundary);
  if (Rule<>nil) and (Col>=0) and (Col<Length(Rule.Parts)) and (Rule.Parts[Col]>=0) then Result:=Rule.Parts[Col];
end;
procedure TTeXTable.SetCellBorders(TopRow,LeftCol,BottomRow,RightCol,Side,Count:Integer);
var I,J,Boundary:Integer; R:TTableRow; Rule:TTableRule;
begin
  if (Rows.Count=0) or (Columns.Count=0) then Exit;
  TopRow:=EnsureRange(TopRow,0,Rows.Count-1); BottomRow:=EnsureRange(BottomRow,TopRow,Rows.Count-1);
  LeftCol:=EnsureRange(LeftCol,0,Columns.Count-1); RightCol:=EnsureRange(RightCol,LeftCol,Columns.Count-1); Count:=EnsureRange(Count,0,2);
  if Side in [0,1] then begin
    Boundary:=TopRow; if Side=1 then Boundary:=BottomRow+1;
    Rule:=RuleAt(Boundary,True); Rule.SizeParts(Columns.Count);
    for J:=LeftCol to RightCol do Rule.Parts[J]:=Count;
  end else if Side in [2,3] then begin
    Boundary:=LeftCol; if Side=3 then Boundary:=RightCol+1;
    for I:=TopRow to BottomRow do begin R:=TTableRow(Rows[I]); if Length(R.Borders)=0 then R.Borders:=Copy(Vertical); R.Borders[Boundary]:=Count; end;
  end;
end;
function TTeXTable.Source(out CellOffset:Integer; Row,Col:Integer):string;
var I,J,P,MaxRule,Value:Integer; R:TTableRow; Spec,Kind,Width,TrimRule,Alignment,CellSource:string; Common,Override,FirstCell:Boolean; Span:TTableSpan;
  procedure Rules(Boundary:Integer);
  var C,First,Level,Minimum:Integer; Format:TTableRuleStyle;
  begin
    Format:=RuleStyle(Boundary); Kind:=Format.Kind; Width:=''; TrimRule:='';
    Result:=Result+Format.Directives;
    if Format.Gap<>'' then Result:=Result+'\addlinespace['+Format.Gap+']'+LineEnding;
    MaxRule:=RuleCount(Boundary); if MaxRule=0 then Exit;
    if Format.Width<>'' then Width:='['+Format.Width+']';
    if Format.Trims<>'' then TrimRule:='('+Format.Trims+')';
    Minimum:=MaxRule;
    for C:=0 to Columns.Count-1 do Minimum:=Min(Minimum,HorizontalLine(Boundary,C));
    for Level:=1 to Minimum do
      if (Minimum=1) and (Kind<>'') then begin
        if Kind='specialrule' then Result:=Result+'\specialrule{'+Format.Width+'}{'+Format.Above+'}{'+Format.Below+'}'+LineEnding
        else if Kind='cmidrule' then Result:=Result+'\cmidrule'+Width+TrimRule+'{1-'+IntToStr(Columns.Count)+'}'+LineEnding
        else Result:=Result+'\'+Kind+Width+LineEnding;
      end else Result:=Result+'\hline'+LineEnding;
    for Level:=Minimum+1 to MaxRule do begin
      C:=0; while C<Columns.Count do begin
        if HorizontalLine(Boundary,C)<Level then begin Inc(C); Continue; end;
        First:=C; while (C<Columns.Count) and (HorizontalLine(Boundary,C)>=Level) do Inc(C);
        if Kind='cmidrule' then Result:=Result+'\cmidrule'+Width+TrimRule+'{'+IntToStr(First+1)+'-'+IntToStr(C)+'}'+LineEnding
        else Result:=Result+'\cline{'+IntToStr(First+1)+'-'+IntToStr(C)+'}'+LineEnding;
      end;
    end;
  end;
begin
  { Promote borders shared by every row into the column specification. Only
    cells that actually differ need a multicolumn wrapper. Repeated clicks
    therefore produce the same source, without nesting redundant commands. }
  for J:=0 to Columns.Count do begin
    Value:=VerticalLine(0,J); Common:=Rows.Count>0;
    for I:=1 to Rows.Count-1 do Common:=Common and (VerticalLine(I,J)=Value);
    if Common then Vertical[J]:=Value;
  end;
  { Keep optional position/width arguments; replace only the column specification. }
  Result:=Prefix; P:=1; ReadTeXCommand(Result,P); ReadTeXGroup(Result,P,'{','}');
  if (Environment='tabular*') or (Environment='tabularx') then ReadTeXGroup(Result,P,'{','}');
  SkipTeXSpace(Result,P); if (P<=Length(Result)) and (Result[P]='[') then ReadTeXGroup(Result,P,'[',']');
  SkipTeXSpace(Result,P); Result:=Copy(Result,1,P-1)+'{'+ColumnSpec+'}'+LineEnding;
  CellOffset:=Length(Result);
  for I:=0 to Rows.Count do begin
    Rules(I);
    if I=Rows.Count then Break;
    R:=TTableRow(Rows[I]);
    if R.ColorSource<>'' then Result:=Result+R.ColorSource+LineEnding;
    if R.Caption then begin
      if I=Row then CellOffset:=Length(Result);
      Result:=Result+Trim(R.Cells[0])+' ';
      if R.Ending='' then Result:=Result+'\\' else Result:=Result+R.Ending;
      Result:=Result+LineEnding; Continue;
    end;
    FirstCell:=True;
    for J:=0 to Columns.Count-1 do begin
      if (J<R.Cells.Count) and (R.Cells[J]=CoveredTableCell) then Continue;
      if not FirstCell then Result:=Result+' & '; FirstCell:=False;
      Span:=CellSpan(I,J);
      if (Span.Columns>1) or (Abs(Span.Rows)>1) then begin
        if (I=Row) and (J=Col) then CellOffset:=Length(Result);
        CellSource:=Trim(R.Cells[J]);
        if Span.Columns>1 then begin
          P:=1; ReadTeXCommand(CellSource,P); ReadTeXGroup(CellSource,P,'{','}'); ReadTeXGroup(CellSource,P,'{','}');
          Spec:=StringOfChar('|',VerticalLine(I,J))+WithoutColumnRules(Span.Alignment)+
            StringOfChar('|',VerticalLine(I,J+Span.Columns));
          CellSource:='\multicolumn{'+IntToStr(Span.Columns)+'}{'+Spec+'}'+Copy(CellSource,P,MaxInt);
        end;
        Result:=Result+CellSource; Continue;
      end;
      Alignment:=Columns[J];
      if Span.Alignment<>'' then Alignment:=WithoutColumnRules(Span.Alignment);
      Override:=VerticalLine(I,J)<>Vertical[J];
      if J=Columns.Count-1 then Override:=Override or (VerticalLine(I,J+1)<>Vertical[J+1]);
      Override:=Override or (Alignment<>Columns[J]);
      if Override then begin
        Spec:=StringOfChar('|',VerticalLine(I,J))+Alignment;
        if J=Columns.Count-1 then Spec:=Spec+StringOfChar('|',VerticalLine(I,J+1));
        Result:=Result+'\multicolumn{1}{'+Spec+'}{';
      end;
      if (I=Row) and (J=Col) then CellOffset:=Length(Result);
      Result:=Result+Trim(Span.Content);
      if Override then Result:=Result+'}';
    end;
    if (I<Rows.Count-1) or (RuleCount(Rows.Count)>0) or (Trim(R.Ending)<>'') then begin
      if R.Ending<>'' then Result:=Result+' '+Trim(R.Ending)
      else Result:=Result+' \\';
    end;
    Result:=Result+LineEnding;
  end;
  Result:=Result+'\end{'+Environment+'}';
end;
function TTeXTable.Edit(Operation:Integer; var Row,Col:Integer):Boolean;
var I,Target,J,First,Last,Boundary:Integer; R:TTableRow; Span:TTableSpan; Affects:Boolean;
  Rule:TTableRule;
begin
  if (Rows.Count=0) or (Columns.Count=0) or not (Operation in [0..11,13]) then Exit(False);
  Result:=True; Row:=EnsureRange(Row,0,Rows.Count-1); Col:=EnsureRange(Col,0,Columns.Count-1);
  if Operation=13 then Exit(SplitCell(Row,Col));
  if ((Operation=6) and (Row=0)) or ((Operation=7) and (Row=Rows.Count-1)) or
     ((Operation=10) and (Col=0)) or ((Operation=11) and (Col=Columns.Count-1)) then Exit(False);
  Target:=Row-1; if Operation=7 then Target:=Row+1;
  if (Operation in [6,7]) and (TTableRow(Rows[Row]).Section<>TTableRow(Rows[Target]).Section) then Exit(False);
  for I:=0 to Rows.Count-1 do begin
    R:=TTableRow(Rows[I]);
    while R.Cells.Count<Columns.Count do R.Cells.Add('');
  end;
  if HasSpans then for I:=Rows.Count-1 downto 0 do
    for J:=Columns.Count-1 downto 0 do begin
      Span:=CellSpan(I,J); Affects:=False;
      if (Operation in [0,1,2,6,7,8]) and (Abs(Span.Rows)>1) then begin
        First:=Min(I,I+Span.Rows+1); Last:=Max(I,I+Span.Rows-1);
        case Operation of
          0:Affects:=(Row>First) and (Row<=Last);
          1:Affects:=(Row>=First) and (Row<Last);
          2,8:Affects:=(Row>=First) and (Row<=Last);
          6:Affects:=(Row>=First) and (Row-1<=Last);
          7:Affects:=(Row+1>=First) and (Row<=Last);
        end;
      end else if (Operation in [3,4,5,9,10,11]) and (Span.Columns>1) then begin
        First:=J; Last:=J+Span.Columns-1;
        case Operation of
          3:Affects:=(Col>First) and (Col<=Last);
          4:Affects:=(Col>=First) and (Col<Last);
          5,9:Affects:=(Col>=First) and (Col<=Last);
          10:Affects:=(Col>=First) and (Col-1<=Last);
          11:Affects:=(Col+1>=First) and (Col<=Last);
        end;
      end;
      if Affects then SplitCell(I,J);
    end;
  InvalidateSpans(nil);
  case Operation of
    0,1,8:begin
      Target:=Row; if Operation<>0 then Inc(Target);
      R:=NewRow; R.Section:=TTableRow(Rows[Row]).Section;
      if Operation=8 then begin
        R.CopyFormat(TTableRow(Rows[Row]));
        R.Borders:=Copy(TTableRow(Rows[Row]).Borders); R.Caption:=TTableRow(Rows[Row]).Caption;
      end;
      for I:=0 to Columns.Count-1 do if Operation=8 then R.Cells.Add(TTableRow(Rows[Row]).Cells[I]) else R.Cells.Add('');
      { Outer rules and longtable section markers stay outside the new row. }
      Boundary:=Row+1; Rows.Insert(Target,R); Insert(0,Horizontal,Boundary);
      if Boundary<FRuleDetails.Count then FRuleDetails.Insert(Boundary,nil);
      Row:=Target;
    end;
    2:begin
      if Rows.Count=1 then begin R:=TTableRow(Rows[0]); for I:=0 to R.Cells.Count-1 do R.Cells[I]:=''; end
      else begin
        Boundary:=Row; Rule:=RuleAt(Row);
        if (Row=0) or ((Rule<>nil) and (Rule.Style.Directives<>'')) then Inc(Boundary);
        Rows.Delete(Row); Delete(Horizontal,Boundary,1);
        if Boundary<FRuleDetails.Count then FRuleDetails.Delete(Boundary);
        Row:=Min(Row,Rows.Count-1); end;
    end;
    3,4,9:begin
      Target:=Col; if Operation<>3 then Inc(Target); Columns.Insert(Target,Columns[Col]); Insert(0,Vertical,Col+1);
      for I:=0 to Rows.Count-1 do begin
        R:=TTableRow(Rows[I]); if R.Caption then Continue;
        if Operation=9 then R.Cells.Insert(Target,R.Cells[Col]) else R.Cells.Insert(Target,'');
        if Length(R.Borders)>0 then Insert(0,R.Borders,Col+1);
      end;
      for I:=0 to FRuleDetails.Count-1 do begin
        Rule:=RuleAt(I);
        if (Rule<>nil) and (Length(Rule.Parts)>0) then Insert(-1,Rule.Parts,Target);
      end;
      Col:=Target;
    end;
    5:begin
      if Columns.Count=1 then begin
        for I:=0 to Rows.Count-1 do begin R:=TTableRow(Rows[I]); if not R.Caption then R.Cells[0]:=''; end;
      end
      else begin
        Columns.Delete(Col);
        for I:=0 to Rows.Count-1 do begin
          R:=TTableRow(Rows[I]); if R.Caption then Continue;
          R.Cells.Delete(Col);
          if Length(R.Borders)>0 then Delete(R.Borders,Max(1,Col),1);
        end;
        for I:=0 to FRuleDetails.Count-1 do begin
          Rule:=RuleAt(I);
          if (Rule<>nil) and (Length(Rule.Parts)>0) then Delete(Rule.Parts,Col,1);
        end;
        Delete(Vertical,Max(1,Col),1); Col:=Min(Col,Columns.Count-1);
      end;
    end;
    6,7:begin Rows.Exchange(Row,Target); Row:=Target; end;
    10,11:begin
      Target:=Col-1; if Operation=11 then Target:=Col+1;
      Columns.Exchange(Col,Target);
      for I:=0 to Rows.Count-1 do begin
        R:=TTableRow(Rows[I]); if R.Caption then Continue;
        R.Cells.Exchange(Col,Target);
      end;
      Col:=Target;
    end;
    else Result:=False;
  end;
end;
end.
