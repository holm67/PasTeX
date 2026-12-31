unit ImportForms;
{ SPDX-License-Identifier: GPL-3.0-or-later }
{$mode objfpc}{$H+}
interface
uses Classes, SysUtils, Types, Forms, Controls, StdCtrls, ExtCtrls, Grids,
  ToolJobs, SpreadsheetData;
type
  TToolStatusEvent=procedure(const Title:string; Running:Boolean) of object;
  TWorksheetGrid=class(TDrawGrid)
  protected
    procedure DrawColumnText(ACol,ARow:Integer; ARect:TRect; AState:TGridDrawState); override;
    procedure DrawTextInCell(ACol,ARow:Integer; ARect:TRect; AState:TGridDrawState); override;
  public
    Data:TDataSheet;
  end;
  TSpreadsheetForm=class(TForm)
  private
    FBook:TDataWorkbook;
    FUpdating:Boolean;
    FInsert:TButton;
    FExtent:TLabel;
    function UpdateExtent(out Cells:TGridRect):Boolean;
    function SelectedCells(out Cells:TGridRect):Boolean;
    procedure GridChanged(Sender:TObject; ACol,ARow:Integer);
    procedure RangeChanged(Sender:TObject);
    procedure SelectAll(Sender:TObject);
    procedure SheetChanged(Sender:TObject);
    procedure Accept(Sender:TObject);
  public
    Sheet:TComboBox;
    RangeEdit:TEdit;
    Header,Borders:TCheckBox;
    Grid:TWorksheetGrid;
    constructor Create(AOwner:TComponent); override;
    procedure Load(const FileName:string);
    function TableSource:string;
    destructor Destroy; override;
  end;
function RunToolJob(Owner:TComponent; Job:TToolJob; const Title:string):Boolean;
function ToolJobBusy:Boolean;
function ToolJobCancelled:Boolean;
procedure CancelToolJob;
var OnToolStatus:TToolStatusEvent;
implementation
uses Math, Dialogs, UITheme;
var ActiveJob:TToolJob; WasCancelled:Boolean;
function Bar(Owner:TComponent; Parent:TWinControl; Align:TAlign; Height:Integer):TPanel;
begin Result:=TPanel.Create(Owner); Result.Parent:=Parent; Result.Align:=Align; Result.Height:=Height; Result.BevelOuter:=bvNone; Result.BorderSpacing.Around:=6; end;
function Button(Owner:TComponent; Parent:TWinControl; const Caption:string; Event:TNotifyEvent; ResultCode:Integer=0):TButton;
begin
  Result:=TButton.Create(Owner); Result.Parent:=Parent; Result.Caption:=Caption; Result.Align:=alLeft; Result.Width:=140;
  Result.BorderSpacing.Right:=6; Result.OnClick:=Event; Result.ModalResult:=ResultCode;
end;
function ToolJobBusy:Boolean;
begin Result:=ActiveJob<>nil; end;
function ToolJobCancelled:Boolean;
begin Result:=WasCancelled; end;
procedure CancelToolJob;
begin if ActiveJob<>nil then begin WasCancelled:=True; ActiveJob.Terminate; end; end;
function RunToolJob(Owner:TComponent; Job:TToolJob; const Title:string):Boolean;
var Message:string;
begin
  if ActiveJob<>nil then raise Exception.Create('Another external tool is already running.');
  ActiveJob:=Job; WasCancelled:=False;
  try
    if Assigned(OnToolStatus) then OnToolStatus(Title+' · running…',True);
    Job.Start;
    while not Job.Finished do begin
      Application.ProcessMessages; if Application.Terminated then CancelToolJob; Sleep(10);
    end;
    Job.WaitFor; Result:=not WasCancelled and (Job.ErrorText='');
  finally
    if not Job.Finished then begin Job.Terminate; Job.WaitFor; end;
    ActiveJob:=nil; Message:=Title+' · finished';
    if WasCancelled then Message:=Title+' · cancelled' else if Job.ErrorText<>'' then Message:=Title+' · '+Job.ErrorText;
    if Assigned(OnToolStatus) then OnToolStatus(Message,False);
  end;
end;
procedure TWorksheetGrid.DrawColumnText(ACol,ARow:Integer; ARect:TRect; AState:TGridDrawState);
begin DrawCellText(ACol,ARow,ARect,AState,ColumnName(ACol-1)); end;
procedure TWorksheetGrid.DrawTextInCell(ACol,ARow:Integer; ARect:TRect; AState:TGridDrawState);
begin
  if (Data<>nil) and (ACol>0) and (ARow>0) then
    DrawCellText(ACol,ARow,ARect,AState,Data.Cell(ARow-1,ACol-1));
end;
constructor TSpreadsheetForm.Create(AOwner:TComponent);
var HeaderPane,Footer:TPanel; L:TLabel; All:TButton;
begin
  inherited CreateNew(AOwner); Caption:='Import spreadsheet'; Position:=poOwnerFormCenter;
  ClientWidth:=850; ClientHeight:=520; Constraints.MinWidth:=640; Constraints.MinHeight:=420;
  FBook:=TDataWorkbook.Create(True); HeaderPane:=Bar(Self,Self,alTop,66);
  L:=TLabel.Create(Self); L.Parent:=HeaderPane; L.Caption:='Worksheet'; L.SetBounds(4,3,220,20);
  Sheet:=TComboBox.Create(Self); Sheet.Parent:=HeaderPane; Sheet.Style:=csDropDownList; Sheet.SetBounds(4,25,224,30);
  L:=TLabel.Create(Self); L.Parent:=HeaderPane; L.Caption:='Cell range'; L.SetBounds(244,3,208,20);
  RangeEdit:=TEdit.Create(Self); RangeEdit.Parent:=HeaderPane; RangeEdit.SetBounds(244,25,212,30);
  RangeEdit.TextHint:='All used cells'; RangeEdit.OnChange:=@RangeChanged;
  All:=TButton.Create(Self); All.Parent:=HeaderPane; All.Caption:='Select all'; All.SetBounds(468,25,132,30); All.OnClick:=@SelectAll;
  Footer:=Bar(Self,Self,alBottom,70);
  Header:=TCheckBox.Create(Self); Header.Parent:=Footer; Header.Caption:='First row is a header'; Header.SetBounds(4,1,225,24); Header.Checked:=True;
  Borders:=TCheckBox.Create(Self); Borders.Parent:=Footer; Borders.Caption:='Table borders'; Borders.SetBounds(240,1,200,24); Borders.Checked:=True;
  FExtent:=TLabel.Create(Self); FExtent.Parent:=Footer; FExtent.SetBounds(430,5,176,24);
  HeaderPane:=Bar(Self,Footer,alBottom,32);
  FInsert:=Button(Self,HeaderPane,'Insert table',@Accept); FInsert.Default:=True; FInsert.Enabled:=False;
  Button(Self,HeaderPane,'Cancel',nil,mrCancel).Cancel:=True;
  Grid:=TWorksheetGrid.Create(Self); Grid.Parent:=Self; Grid.Align:=alClient;
  Grid.FixedCols:=1; Grid.FixedRows:=1; Grid.DefaultColWidth:=110; Grid.ColWidths[0]:=66;
  Grid.Options:=[goHorzLine,goVertLine,goFixedHorzLine,goFixedVertLine,goColSizing,goRangeSelect,goDrawFocusSelected,goFixedRowNumbering,goThumbTracking];
  Grid.OnAfterSelection:=@GridChanged; Sheet.OnChange:=@SheetChanged;
  ApplyTheme(Self);
end;
destructor TSpreadsheetForm.Destroy;
begin if Grid<>nil then Grid.Data:=nil; FBook.Free; inherited; end;
procedure TSpreadsheetForm.Load(const FileName:string);
var I:Integer;
begin
  Grid.Data:=nil; Sheet.Items.Clear; FBook.Load(FileName);
  for I:=0 to FBook.Count-1 do Sheet.Items.Add(TDataSheet(FBook[I]).Name);
  Sheet.ItemIndex:=0; SheetChanged(nil);
end;
procedure TSpreadsheetForm.SheetChanged(Sender:TObject);
var S:TDataSheet;
begin
  if (Sheet.ItemIndex<0) or (Sheet.ItemIndex>=FBook.Count) then Exit;
  S:=TDataSheet(FBook[Sheet.ItemIndex]); Grid.Data:=S;
  FUpdating:=True; Grid.BeginUpdate;
  try
    Grid.RowCount:=Max(2,S.RowCount+1); Grid.ColCount:=Max(2,S.Columns+1);
    Grid.Row:=1; Grid.Col:=1; Grid.TopRow:=1; Grid.LeftCol:=1;
    RangeEdit.Clear;
  finally Grid.EndUpdate; FUpdating:=False; end;
  Caption:='Import spreadsheet — '+IntToStr(S.RowCount)+' rows × '+IntToStr(S.Columns)+' columns';
  RangeChanged(nil);
end;
function TSpreadsheetForm.SelectedCells(out Cells:TGridRect):Boolean;
begin
  Result:=False; if Grid.Data=nil then Exit;
  Cells:=Rect(0,0,Grid.Data.Columns-1,Grid.Data.RowCount-1);
  if (Cells.Bottom<0) or (Cells.Right<0) then Exit;
  if Trim(RangeEdit.Text)='' then Exit(True);
  Result:=DataRange(RangeEdit.Text,Cells.Top,Cells.Left,Cells.Bottom,Cells.Right) and
    (Cells.Right<Grid.Data.Columns) and (Cells.Bottom<Grid.Data.RowCount);
end;
function TSpreadsheetForm.UpdateExtent(out Cells:TGridRect):Boolean;
begin
  Result:=SelectedCells(Cells); FInsert.Enabled:=Result;
  if Result then FExtent.Caption:='Selected  '+IntToStr(Cells.Bottom-Cells.Top+1)+' × '+IntToStr(Cells.Right-Cells.Left+1)
  else if Trim(RangeEdit.Text)='' then FExtent.Caption:='Empty worksheet'
  else FExtent.Caption:='Check range (A1:D20)';
end;
procedure TSpreadsheetForm.RangeChanged(Sender:TObject);
var Cells:TGridRect;
begin
  if FUpdating then Exit;
  if not UpdateExtent(Cells) then begin Grid.Selection:=Rect(-1,-1,-1,-1); Exit; end;
  FUpdating:=True;
  try
    Grid.Col:=Cells.Left+1; Grid.Row:=Cells.Top+1;
    Grid.Selection:=Rect(Grid.Col,Grid.Row,Cells.Right+1,Cells.Bottom+1);
  finally FUpdating:=False; end;
end;
procedure TSpreadsheetForm.SelectAll(Sender:TObject);
begin if RangeEdit.Text<>'' then RangeEdit.Clear else RangeChanged(nil); end;
procedure TSpreadsheetForm.GridChanged(Sender:TObject; ACol,ARow:Integer);
var Cells:TGridRect; Address:string;
begin
  if FUpdating or (Grid.Data=nil) then Exit;
  Cells:=Grid.Selection; if (Cells.Left<1) or (Cells.Top<1) then Exit;
  Address:=ColumnName(Cells.Left-1)+IntToStr(Cells.Top);
  if (Cells.Right<>Cells.Left) or (Cells.Bottom<>Cells.Top) then
    Address:=Address+':'+ColumnName(Cells.Right-1)+IntToStr(Cells.Bottom);
  FUpdating:=True;
  try RangeEdit.Text:=Address; UpdateExtent(Cells);
  finally FUpdating:=False; end;
end;
function TSpreadsheetForm.TableSource:string;
var Cells:TGridRect;
begin
  if not SelectedCells(Cells) then Exit('');
  Result:=Grid.Data.TeX(Cells.Top,Cells.Left,Cells.Bottom,Cells.Right,Header.Checked,Borders.Checked);
end;
procedure TSpreadsheetForm.Accept(Sender:TObject);
begin if FInsert.Enabled then ModalResult:=mrOK; end;
end.
