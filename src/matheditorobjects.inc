{ SPDX-License-Identifier: GPL-3.0-or-later }
function TMathEditor.CurrentParagraphStyle:string;
begin LoadRegistry; Result:=ParagraphStyleName(CurrentNode,FRegistry); end;
function TMathEditor.EditingSourcePreview:Boolean;
var N:TMathNode;
begin
  Result:=FFormulaSourceMode; if not Result or not FParagraph then Exit;
  N:=CurrentNode; while (N<>nil) and not IsSourcePreviewNode(N) do N:=N.Parent;
  Result:=(N<>nil) and (MathSourceOffset(N)-Length(N.Prefix)=FSourcePreviewStart);
end;
function TMathEditor.TableNode:TMathNode;
begin Result:=CurrentNode; while (Result<>nil) and (Result.Kind<>mkTable) do Result:=Result.Parent; end;
function TMathEditor.FloatNode:TMathNode;
begin
  Result:=CurrentNode;
  while (Result<>nil) and not ((Result.Kind=mkEnvironment) and FloatEnvironment(Result.Text)) do Result:=Result.Parent;
end;
function TMathEditor.EditingTable:Boolean;
begin Result:=TableNode<>nil; end;
function TMathEditor.EditingTheorem:Boolean;
var N:TMathNode;
begin
  LoadRegistry; N:=CurrentNode;
  while N<>nil do begin
    if (N.Kind=mkEnvironment) and ((N.Text='proof') or FRegistry.IsTheorem(N.Text)) then Exit(True);
    N:=N.Parent;
  end;
  Result:=False;
end;
function TMathEditor.EditingFigure:Boolean;
var N:TMathNode;
begin
  N:=CurrentNode;
  while N<>nil do begin if IsFigureNode(N) then Exit(True); N:=N.Parent; end;
  Result:=False;
end;
function TMathEditor.EnvironmentNode(const EnvironmentName:string):TMathNode;
var N:TMathNode;
    Environment:string;
begin
  Result:=nil; N:=CurrentNode;
  while N<>nil do begin
    Environment:=MathEnvironmentName(N);
    if (Environment='') and (N.Kind in [mkEnvironment,mkVerbatim]) then Environment:=N.Text;
    if (Environment<>'') and ((EnvironmentName='') or (Environment=EnvironmentName)) then Exit(N);
    N:=N.Parent;
  end;
end;
function TMathEditor.CurrentEnvironmentName:string;
var N:TMathNode;
begin
  Result:=''; N:=EnvironmentNode(''); if N=nil then Exit;
  Result:=MathEnvironmentName(N);
  if (Result='') and (N.Kind in [mkEnvironment,mkVerbatim]) then Result:=N.Text;
end;
function TMathEditor.CurrentEnvironmentSource(const EnvironmentName:string):string;
var N:TMathNode;
begin Result:=''; N:=EnvironmentNode(EnvironmentName); if N<>nil then Result:=N.TeX; end;
procedure TMathEditor.ReplaceEnvironment(const Value:string; const EnvironmentName:string);
var N:TMathNode; A,Offset,OldLength:Integer;
begin
  N:=EnvironmentNode(EnvironmentName); if N=nil then Exit;
  A:=MathSourceOffset(N)-Length(N.Prefix); OldLength:=Length(N.TeX);
  Offset:=EnsureRange(SourceCaret-A+Length(Value)-OldLength,0,Length(Value));
  Commit(Copy(FSource,1,A)+Value+Copy(FSource,A+OldLength+1,MaxInt),A+Offset);
end;
function TMathEditor.FormatTableSelection(const Category,Prefix:string):Boolean;
var N,CellRoot:TMathNode; Model:TTeXTable; TopRow,LeftCol,BottomRow,RightCol,R,C,A,FirstOffset,LastOffset,LastSize:Integer;
    S,Content:string;
begin
  Result:=SelectedCells(N,TopRow,LeftCol,BottomRow,RightCol); if not Result then Exit;
  Model:=TTeXTable.Create;
  try
    if not Model.Load(N.TeX) then Exit;
    for R:=TopRow to BottomRow do for C:=LeftCol to Min(RightCol,TTableRow(Model.Rows[R]).Cells.Count-1) do begin
      S:=Model.CellContent(R,C); CellRoot:=ParseParagraph(S,FRegistry);
      try Content:=ProseFragment(CellRoot,S,0,Length(S),Category);
      finally CellRoot.Free; end;
      if (Prefix<>'') and (Trim(Content)<>'') then Content:=Prefix+Content+'}';
      TTableRow(Model.Rows[R]).Cells[C]:=Content;
    end;
    A:=MathSourceOffset(N)-Length(N.Prefix); Model.Source(FirstOffset,TopRow,LeftCol);
    S:=Model.Source(LastOffset,BottomRow,RightCol); LastSize:=Length(Trim(Model.CellContent(BottomRow,RightCol)));
    Commit(Copy(FSource,1,A)+S+Copy(FSource,A+Length(N.TeX)+1,MaxInt),A+LastOffset+LastSize);
    SetSourceSelection(A+FirstOffset,A+LastOffset+LastSize);
  finally Model.Free; end;
end;
function TMathEditor.CurrentTableSource:string;
var N:TMathNode;
begin N:=TableNode; Result:=''; if N<>nil then Result:=N.TeX; end;
function TMathEditor.CurrentFloatSource:string;
var N:TMathNode;
begin N:=FloatNode; Result:=''; if N<>nil then Result:=N.TeX; end;
function FindFigure(Node:TMathNode):TMathNode;
var I:Integer;
begin
  Result:=nil; if Node=nil then Exit;
  if (Node.Kind=mkTextCommand) and ((Pos('\includegraphics',Node.Text)=1) or (Pos('\includepdf',Node.Text)=1)) then Exit(Node);
  for I:=0 to Node.Children.Count-1 do begin Result:=FindFigure(TMathNode(Node.Children[I])); if Result<>nil then Exit; end;
end;
function TMathEditor.CurrentFigureSource:string;
var N:TMathNode;
begin
  Result:=''; N:=CurrentNode; if FindFigure(N)=nil then N:=FloatNode;
  N:=FindFigure(N); if N<>nil then Result:=N.TeX;
end;
function BoxAtCaret(Node:TMathNode):TMathNode;
begin
  Result:=Node; while (Result<>nil) and not IsBoxNode(Result) do Result:=Result.Parent;
end;
function TMathEditor.CurrentBoxSource:string;
var N:TMathNode;
begin N:=BoxAtCaret(CurrentNode); Result:=''; if N<>nil then Result:=N.TeX; end;
procedure TMathEditor.ReplaceBox(const Value:string);
var N:TMathNode; A,Offset:Integer;
begin
  N:=BoxAtCaret(CurrentNode); if N=nil then Exit; A:=MathSourceOffset(N)-Length(N.Prefix);
  Offset:=EnsureRange(SourceCaret-A+Length(Value)-Length(N.TeX),0,Length(Value));
  Commit(Copy(FSource,1,A)+Value+Copy(FSource,A+Length(N.TeX)+1,MaxInt),A+Offset);
end;
procedure TMathEditor.EditBoxSource;
var N:TMathNode; A:Integer;
begin
  N:=BoxAtCaret(CurrentNode); if N=nil then Exit; A:=MathSourceOffset(N)-Length(N.Prefix);
  SetSourceSelection(A,A+Length(N.TeX)); ToggleSelectionSource;
end;
function DiagramNode(Node:TMathNode):TMathNode;
var I:Integer;
begin
  Result:=nil; if Node=nil then Exit;
  if IsDiagramSource(Node.TeX) then Exit(Node);
  for I:=0 to Node.Children.Count-1 do begin Result:=DiagramNode(TMathNode(Node.Children[I])); if Result<>nil then Exit; end;
end;
function TMathEditor.CurrentDiagramSource:string;
var N:TMathNode;
begin
  N:=CurrentNode; while (N<>nil) and not IsDiagramSource(N.TeX) do N:=N.Parent;
  if N=nil then N:=DiagramNode(FloatNode);
  Result:=''; if N<>nil then Result:=N.TeX;
end;
procedure TMathEditor.ReplaceDiagram(const Value:string);
var N:TMathNode; A:Integer;
begin
  N:=CurrentNode; while (N<>nil) and not IsDiagramSource(N.TeX) do N:=N.Parent;
  if N=nil then N:=DiagramNode(FloatNode); if N=nil then Exit;
  A:=MathSourceOffset(N)-Length(N.Prefix);
  Commit(Copy(FSource,1,A)+Value+Copy(FSource,A+Length(N.TeX)+1,MaxInt),A);
end;
procedure TMathEditor.GetSourceSelection(out Anchor,Focus:Integer);
var A,B:Integer; N:TMathNode;
begin
  Focus:=FSelectionFocus; if Focus<0 then Focus:=SourceCaret;
  Anchor:=FSelectionAnchor; if Anchor<0 then Anchor:=Focus;
  if SelectionRange(A,B) then begin
    if Focus<Anchor then begin Anchor:=B; Focus:=A; end else begin Anchor:=A; Focus:=B; end;
  end else if FSelected then begin
    N:=CurrentNode; if N<>nil then begin Anchor:=MathSourceOffset(N); Focus:=Anchor+Length(N.Text); end;
  end;
end;
function TMathEditor.SelectedCells(out Table:TMathNode; out TopRow,LeftCol,BottomRow,RightCol:Integer):Boolean;
var Focus:Integer;
begin
  Table:=nil;
  if FSelectionAnchor<0 then Exit(False);
  Focus:=FSelectionFocus; if Focus<0 then Focus:=SourceCaret;
  if Focus=FSelectionAnchor then Exit(False);
  if (FCellRange.Anchor<>FSelectionAnchor) or (FCellRange.Focus<>Focus) then begin
    with FCellRange.Cells do
      TableCellSelection(FRoot,FSelectionAnchor,Focus,FCellRange.Table,Top,Left,Bottom,Right);
    FCellRange.Anchor:=FSelectionAnchor; FCellRange.Focus:=Focus;
  end;
  Table:=FCellRange.Table; Result:=Table<>nil;
  TopRow:=FCellRange.Cells.Top; LeftCol:=FCellRange.Cells.Left;
  BottomRow:=FCellRange.Cells.Bottom; RightCol:=FCellRange.Cells.Right;
end;
function TMathEditor.SelectingTableCells:Boolean;
var N:TMathNode; TopRow,LeftCol,BottomRow,RightCol:Integer;
begin
  Result:=SelectedCells(N,TopRow,LeftCol,BottomRow,RightCol);
end;
function TMathEditor.SelectedSourceRanges:TSourceRanges;
var N:TMathNode; TopRow,LeftCol,BottomRow,RightCol,A,B:Integer;
begin
  Result:=nil;
  if SelectedCells(N,TopRow,LeftCol,BottomRow,RightCol) then Exit(TableCellSourceRanges(N,TopRow,LeftCol,BottomRow,RightCol));
  if SelectionRange(A,B) then begin SetLength(Result,1); Result[0].Start:=A; Result[0].Finish:=B; end;
end;
function TMathEditor.TableSelectionText:string;
var Ranges:TSourceRanges; I:Integer;
begin
  Result:=''; if not SelectingTableCells then Exit; Ranges:=SelectedSourceRanges;
  for I:=0 to High(Ranges) do begin
    if I>0 then begin
      if Ranges[I].Row<>Ranges[I-1].Row then Result:=Result+LineEnding else Result:=Result+#9;
    end;
    Result:=Result+Trim(Copy(FSource,Ranges[I].Start+1,Ranges[I].Finish-Ranges[I].Start));
  end;
end;
procedure TMathEditor.CommitTable(Node:TMathNode; const Value:string; Start,Offset,SelectionEnd:Integer);
begin
  Commit(Copy(FSource,1,Start)+Value+Copy(FSource,Start+MathSourceLength(Node)+1,MaxInt),Start+Offset);
  if SelectionEnd>=0 then SetSourceSelection(Start+Offset,Start+SelectionEnd)
  else NotifySelection;
end;
function TMathEditor.ReplaceTableSelection(const Value:string):Boolean;
var N:TMathNode; Model:TTeXTable; TopRow,LeftCol,BottomRow,RightCol,R,C,A,Offset:Integer; S:string; Lines,Cells:TStringList;
begin
  Result:=SelectedCells(N,TopRow,LeftCol,BottomRow,RightCol); if not Result then Exit;
  Model:=TTeXTable.Create; Lines:=TStringList.Create; Cells:=TStringList.Create;
  try
    if not Model.Load(N.TeX) then Exit; Lines.Text:=Value; Cells.Delimiter:=#9; Cells.StrictDelimiter:=True;
    for R:=TopRow to BottomRow do begin
      Cells.Clear; if R-TopRow<Lines.Count then Cells.DelimitedText:=Lines[R-TopRow];
      for C:=LeftCol to RightCol do begin
        while TTableRow(Model.Rows[R]).Cells.Count<=C do TTableRow(Model.Rows[R]).Cells.Add('');
        S:=''; if C-LeftCol<Cells.Count then S:=Cells[C-LeftCol]; TTableRow(Model.Rows[R]).Cells[C]:=S;
      end;
    end;
    A:=MathSourceOffset(N)-Length(N.Prefix); S:=Model.Source(Offset,TopRow,LeftCol);
    CommitTable(N,S,A,Offset);
  finally Cells.Free; Lines.Free; Model.Free; end;
end;
procedure TMathEditor.InsertBody(const Value:string; CaretOffset:Integer);
var A,B,Advance:Integer; S:string;
begin
  if InMath and ((Pos('\begin{table',Value)>0) or (Pos('\begin{tabular',Value)>0)) then Exit;
  if not SelectionRange(A,B) then begin A:=SourceCaret; B:=A; end;
  S:=ReplaceProseRange(FRoot,FSource,A,B,Value,Advance,False);
  Commit(S,Advance-Length(Value)+EnsureRange(CaretOffset,0,Length(Value)));
end;
function TMathEditor.EditTableBorder(Side,Count:Integer):Boolean;
var N:TMathNode; Model:TTeXTable; A,TopRow,LeftCol,BottomRow,RightCol,Offset,EndOffset,OwnerRow:Integer; S:string; Selected:Boolean; Span:TTableSpan;
begin
  Result:=False;
  Selected:=SelectedCells(N,TopRow,LeftCol,BottomRow,RightCol);
  if not Selected then N:=TableNode; if N=nil then Exit;
  Model:=TTeXTable.Create;
  try
    if not Model.Load(N.TeX) then Exit; A:=MathSourceOffset(N)-Length(N.Prefix);
    if Selected then OwnerRow:=TopRow
    else begin
      Model.CellAt(SourceCaret-A,TopRow,LeftCol); OwnerRow:=TopRow;
      Span:=Model.CellSpan(TopRow,LeftCol); BottomRow:=TopRow+Span.Rows-1;
      if Span.Rows<0 then begin Inc(TopRow,Span.Rows+1); BottomRow:=OwnerRow; end;
      RightCol:=LeftCol+Span.Columns-1;
    end;
    Model.SetCellBorders(TopRow,LeftCol,BottomRow,RightCol,Side,Count);
    S:=Model.Source(Offset,OwnerRow,LeftCol); EndOffset:=-1;
    if Selected then begin
      Model.Source(EndOffset,BottomRow,RightCol);
      Inc(EndOffset,Length(Trim(Model.CellContent(BottomRow,RightCol))));
    end;
    CommitTable(N,S,A,Offset,EndOffset); Result:=True;
  finally Model.Free; end;
end;
procedure TMathEditor.GetTableActions(out States:TTableActionStates);
var N,SelectedTable:TMathNode; Model:TTeXTable; A,R,C,TopRow,LeftCol,BottomRow,RightCol,I,Side,Value:Integer;
    Selected:Boolean; Span:TTableSpan;
begin
  FillChar(States,SizeOf(States),0); N:=TableNode; if N=nil then Exit;
  Model:=ReadOnlyTable(N); if Model=nil then Exit;
  A:=MathSourceOffset(N)-Length(N.Prefix);
  Model.CellAt(SourceCaret-A,R,C);
  if TTableRow(Model.Rows[R]).Caption then Exit;
  Selected:=SelectedCells(SelectedTable,TopRow,LeftCol,BottomRow,RightCol);
  States[0]:=Model.Rows.Count<100; States[1]:=States[0]; States[8]:=States[0];
  States[3]:=Model.Columns.Count<100; States[4]:=States[3]; States[9]:=States[3];
  States[2]:=Model.Rows.Count>1; States[5]:=Model.Columns.Count>1;
  if not States[2] then for I:=0 to Model.Columns.Count-1 do
    if Trim(Model.CellContent(R,I))<>'' then begin States[2]:=True; Break; end;
  if not States[5] then for I:=0 to Model.Rows.Count-1 do
    if Trim(Model.CellContent(I,C))<>'' then begin States[5]:=True; Break; end;
  States[6]:=(R>0) and not TTableRow(Model.Rows[R-1]).Caption and (TTableRow(Model.Rows[R-1]).Section=TTableRow(Model.Rows[R]).Section);
  States[7]:=(R<Model.Rows.Count-1) and not TTableRow(Model.Rows[R+1]).Caption and (TTableRow(Model.Rows[R+1]).Section=TTableRow(Model.Rows[R]).Section);
  States[10]:=C>0; States[11]:=C<Model.Columns.Count-1;
  Span:=Model.CellSpan(R,C); States[13]:=(Model.Rows.Count<100) or (Model.Columns.Count<100) or
    (Span.Columns>1) or (Abs(Span.Rows)>1);
  if not Selected then begin
    TopRow:=R; BottomRow:=R+Span.Rows-1; if Span.Rows<0 then begin TopRow:=R+Span.Rows+1; BottomRow:=R; end;
    LeftCol:=C; RightCol:=C+Span.Columns-1;
  end;
  for Side:=0 to 3 do begin
    if Side<2 then begin
      R:=TopRow; if Side=1 then R:=BottomRow+1;
      for I:=LeftCol to RightCol do begin Value:=Model.HorizontalLine(R,I); States[14+Side]:=States[14+Side] or (Value<>1); States[18+Side]:=States[18+Side] or (Value>0); end;
    end else begin
      C:=LeftCol; if Side=3 then C:=RightCol+1;
      for I:=TopRow to BottomRow do begin Value:=Model.VerticalLine(I,C); States[14+Side]:=States[14+Side] or (Value<>1); States[18+Side]:=States[18+Side] or (Value>0); end;
    end;
  end;
  if Selected and (SelectedTable=N) then States[12]:=Model.CanMerge(TopRow,LeftCol,BottomRow,RightCol);
end;
function TMathEditor.SplitTableCell(Rows,Columns:Integer; Borders:Boolean):Boolean;
var N:TMathNode; Model:TTeXTable; A,R,C,Offset,FirstRow:Integer; Source:string; Span:TTableSpan;
begin
  Result:=False; N:=TableNode; if N=nil then Exit; Model:=TTeXTable.Create;
  try
    if not Model.Load(N.TeX) then Exit; A:=MathSourceOffset(N)-Length(N.Prefix);
    Model.CellAt(SourceCaret-A,R,C);
    Model.CellOwner(R,C); Span:=Model.CellSpan(R,C); FirstRow:=R;
    if Span.Rows<0 then Inc(FirstRow,Span.Rows+1);
    if not Model.SubdivideCell(R,C,Rows,Columns,Borders) then Exit;
    Source:=Model.Source(Offset,FirstRow,C);
    CommitTable(N,Source,A,Offset); Result:=True;
  finally Model.Free; end;
end;
function TMathEditor.EditTable(Operation:Integer):Boolean;
var N,Table:TMathNode; Model:TTeXTable; A,Row,Col,Offset,TopRow,LeftCol,BottomRow,RightCol,I:Integer; S:string;
begin
  Result:=False; N:=TableNode; if N=nil then Exit; Model:=TTeXTable.Create;
  try
    if not Model.Load(N.TeX) then Exit;
    A:=MathSourceOffset(N)-Length(N.Prefix); Model.CellAt(SourceCaret-A,Row,Col);
    if Operation=12 then begin
      if not SelectedCells(Table,TopRow,LeftCol,BottomRow,RightCol) then Exit;
      if not Model.MergeCells(TopRow,LeftCol,BottomRow,RightCol) then Exit;
      Row:=TopRow; Col:=LeftCol;
    end else if (Operation in [2,5]) and SelectedCells(Table,TopRow,LeftCol,BottomRow,RightCol) then begin
      if Operation=2 then for I:=BottomRow downto TopRow do begin Row:=I; Col:=LeftCol; Model.Edit(2,Row,Col); end
      else for I:=RightCol downto LeftCol do begin Col:=I; Row:=TopRow; Model.Edit(5,Row,Col); end;
    end else if not Model.Edit(Operation,Row,Col) then Exit;
    S:=Model.Source(Offset,Row,Col);
    CommitTable(N,S,A,Offset); Result:=True;
  finally Model.Free; end;
end;
procedure TMathEditor.ReplaceTable(const Value:string; Row,Col:Integer);
var N:TMathNode; Model:TTeXTable; A,Offset:Integer; S:string;
begin
  N:=TableNode; if N=nil then Exit; A:=MathSourceOffset(N)-Length(N.Prefix); Model:=TTeXTable.Create;
  try
    if (Row<0) or (Col<0) then begin if Model.Load(N.TeX) then Model.CellAt(SourceCaret-A,Row,Col) else begin Row:=0; Col:=0; end; end;
    S:=Value; Offset:=0; if Model.Load(S) then S:=Model.Source(Offset,Row,Col);
    CommitTable(N,S,A,Offset);
  finally Model.Free; end;
end;
function TMathEditor.MoveTable(RowDelta,ColDelta:Integer; AtBoundary:Boolean):Boolean;
var N,Row,Cell,Field:TMathNode; R,C,I,Stop,A,B,Offset,Relative,Target,Best,BestCaret,Distance,BestDistance,Base,X:Integer;
    Regions:TDraftRegions; Point:TPoint;
    Order:TTableRowOrder; Model:TTeXTable; RowCount:Integer;
  function TableRow(Index:Integer):TMathNode;
  begin
    if Length(Order)>0 then Index:=Order[Index];
    Result:=TMathNode(N.Children[Index]);
  end;
  procedure CellBounds;
  begin
    A:=MathSourceOffset(Cell); B:=A+MathSourceLength(Cell)-Length(Cell.Prefix)-Length(Cell.Suffix);
  end;
  procedure LeaveTable(Direction:Integer);
  var K,Index,OldDocumentIndex,OldActive:Integer; Candidate,OldRoot:TMathNode;
  begin
    if RowDelta<>0 then begin
      { A float caption can follow the table in source while appearing above
        it. Vertical movement must leave through the next visible line. }
      FSelected:=False; FSelectionAnchor:=-1; FSelectionFocus:=-1;
      if MoveVertical(Direction,N) then Exit;
      if Assigned(FBoundary) then begin
        OldRoot:=FRoot; OldDocumentIndex:=FDocumentIndex; OldActive:=FActive;
        FBoundary(Self,Direction,False);
        if (FRoot<>OldRoot) or (FDocumentIndex<>OldDocumentIndex) or (FActive<>OldActive) then Exit;
      end;
      { At the document edge there is no adjacent paragraph. Use the literal
        insertion field outside the table instead of staying in the last cell. }
    end;
    Index:=FActive; K:=Index+Direction;
    while (K>=0) and (K<FFields.Count) do begin
      Candidate:=TMathNode(FFields[K]);
      if not InsideNode(Candidate,N) then begin
        FActive:=K; FCaret:=0; if Direction<0 then FCaret:=UTF8Length(Candidate.Text);
        FSelected:=False; FSelectionAnchor:=-1; FSelectionFocus:=-1; FVerticalRun:=RowDelta<>0;
        Invalidate; NotifySelection; Exit;
      end;
      Inc(K,Direction);
    end;
    if Assigned(FBoundary) then FBoundary(Self,Direction,False);
  end;
begin
  Result:=False; N:=TableNode; if N=nil then Exit;
  Cell:=CurrentNode; while (Cell<>nil) and (Cell.Kind<>mkTableCell) do Cell:=Cell.Parent;
  if Cell=nil then Exit; Row:=Cell.Parent; R:=N.Children.IndexOf(Row); C:=Row.Children.IndexOf(Cell);
  Order:=nil; RowCount:=N.Children.Count;
  if N.Text='longtable' then begin
    Model:=ReadOnlyTable(N); if Model=nil then Exit;
    Order:=Model.VisualRows; RowCount:=Length(Order);
    for I:=0 to High(Order) do if Order[I]=R then begin R:=I; Break; end;
  end;
  CellBounds; Offset:=SourceCaret;
  if AtBoundary then begin
    if (ColDelta<0) and (Trim(Copy(FSource,A+1,Max(0,Offset-A)))<>'') then Exit;
    if (ColDelta>0) and (Trim(Copy(FSource,Offset+1,Max(0,B-Offset)))<>'') then Exit;
  end;
  if RowDelta<>0 then begin
    EnsureDraft; Point:=CaretPoint;
    if not FVerticalRun then FVerticalX:=Point.X;
    FVerticalRun:=True;
  end else FVerticalRun:=False;
  Result:=True; Relative:=Max(0,Offset-A);
  repeat
    Inc(R,RowDelta); Inc(C,ColDelta);
    if (R<0) or (R>=RowCount) then begin LeaveTable(IfThen((RowDelta<0) or (ColDelta<0),-1,1)); Exit; end;
    Row:=TableRow(R);
    if ColDelta<>0 then begin
      if C>=Row.Children.Count then begin Inc(R); C:=0; end;
      if C<0 then begin Dec(R); if R>=0 then C:=TableRow(R).Children.Count-1; end;
    end;
    if (R<0) or (R>=RowCount) then begin LeaveTable(IfThen((RowDelta<0) or (ColDelta<0),-1,1)); Exit; end;
    Row:=TableRow(R); C:=EnsureRange(C,0,Row.Children.Count-1); Cell:=TMathNode(Row.Children[C]);
  until not Cell.Hidden;
  CellBounds;
  Target:=A+Min(Relative,B-A); if ColDelta<>0 then begin Target:=A; if AtBoundary and (ColDelta<0) then Target:=B; end;
  { A source offset can land on a dollar or macro prefix. Restrict the
    destination to editable stops in this cell. }
  Best:=-1; BestCaret:=0; BestDistance:=MaxInt;
  if RowDelta<>0 then begin
    Regions:=FDraft.Regions; X:=FVerticalX-ImageLeft; Base:=0;
    for I:=0 to High(Regions) do if Regions[I].ID=Cell.ID then begin Base:=Regions[I].Bounds.Top+Regions[I].Baseline; Break; end;
    for I:=0 to High(Regions) do begin
      Field:=FDraft.FieldLookup.Find(Regions[I].ID);
      if not InsideNode(Field,Cell) then Continue;
      Distance:=FieldDistance(Regions[I],Field,X,Stop)+4*Abs(Regions[I].Bounds.Top+Regions[I].Baseline-Base);
      if Distance<BestDistance then begin BestDistance:=Distance; Best:=FFields.IndexOf(Field); BestCaret:=Stop; end;
    end;
  end else
    for I:=0 to FFields.Count-1 do begin
      Field:=TMathNode(FFields[I]); if not InsideNode(Field,Cell) then Continue;
      A:=MathSourceOffset(Field); B:=A+Length(Field.Text); Distance:=Max(A-Target,Max(Target-B,0));
      if Distance<BestDistance then begin
        BestDistance:=Distance; Best:=I; BestCaret:=FieldCharOffset(Field.Text,Target-A);
      end;
    end;
  if Best>=0 then begin FActive:=Best; FCaret:=EnsureRange(BestCaret,0,UTF8Length(CurrentNode.Text)); end;
  FSelected:=False; FSelectionAnchor:=-1; FSelectionFocus:=-1; Invalidate;
  NotifySelection;
end;
procedure TMathEditor.ReplaceFloat(const Value:string);
var N:TMathNode; A:Integer;
begin
  N:=FloatNode; if N=nil then Exit; A:=MathSourceOffset(N)-Length(N.Prefix);
  Commit(Copy(FSource,1,A)+Value+Copy(FSource,A+Length(N.TeX)+1,MaxInt),A+Min(Length(N.Prefix),Length(Value)));
end;
procedure TMathEditor.ReplaceFigure(const Value:string);
var N:TMathNode; A:Integer;
begin
  N:=FindFigure(CurrentNode); if N=nil then N:=FindFigure(FloatNode); if N=nil then Exit;
  A:=MathSourceOffset(N)-Length(N.Prefix);
  Commit(Copy(FSource,1,A)+Value+Copy(FSource,A+Length(N.TeX)+1,MaxInt),A+Length(Value));
end;
