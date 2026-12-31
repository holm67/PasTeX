unit SpreadsheetData;
{ SPDX-License-Identifier: GPL-3.0-or-later }
{$mode objfpc}{$H+}
interface
uses Classes, SysUtils, Contnrs;
type
  TDataSheet=class
  private
    type TCell=record Column:Integer; Value:string; end;
    var
      FRows:array of array of TCell;
      FCount:Integer;
    function FindCell(Row,Column:Integer; out Index:Integer):Boolean;
  public
    Name:string;
    Columns:Integer;
    procedure Put(Row,Column:Integer; const Value:string);
    function Cell(Row,Column:Integer):string;
    function RowCount:Integer;
    function TeX(Top,Left,Bottom,Right:Integer; Header,Borders:Boolean):string;
  end;
  TDataWorkbook=class(TObjectList)
    procedure Load(const FileName:string);
  end;
function DataRange(const Text:string; out Top,Left,Bottom,Right:Integer):Boolean;
function ColumnName(Column:Integer):string;
implementation
uses DOM, ArchiveXML, Math, Gzio, TeXEditing, SourceBuffers;
const MaxRows=10000; MaxColumns=1024; MaxCells=200000;
function TDataSheet.FindCell(Row,Column:Integer; out Index:Integer):Boolean;
var Last,Mid:Integer;
begin
  Index:=0; Last:=Length(FRows[Row]);
  if (Last=0) or (FRows[Row][Last-1].Column<Column) then begin Index:=Last; Exit(False); end;
  while Index<Last do begin
    Mid:=(Index+Last) div 2;
    if FRows[Row][Mid].Column<Column then Index:=Mid+1 else Last:=Mid;
  end;
  Result:=FRows[Row][Index].Column=Column;
end;
procedure TDataSheet.Put(Row,Column:Integer; const Value:string);
var Item:TCell; I:Integer;
begin
  if Value='' then Exit;
  if (Row<0) or (Row>=MaxRows) or (Column<0) or (Column>=MaxColumns) then
    raise Exception.Create('Import supports 10,000 rows and 1,024 columns per worksheet.');
  if Row>=Length(FRows) then SetLength(FRows,Row+1);
  if FindCell(Row,Column,I) then begin FRows[Row][I].Value:=Value; Exit; end;
  if FCount>=MaxCells then raise Exception.Create('Import supports 200,000 populated cells per worksheet.');
  Item.Column:=Column; Item.Value:=Value; Insert(Item,FRows[Row],I);
  Inc(FCount); Columns:=Max(Columns,Column+1);
end;
function TDataSheet.Cell(Row,Column:Integer):string;
var I:Integer;
begin
  if (Row>=0) and (Row<Length(FRows)) and FindCell(Row,Column,I) then Exit(FRows[Row][I].Value);
  Result:='';
end;
function TDataSheet.RowCount:Integer;
begin Result:=Length(FRows); end;
function TDataSheet.TeX(Top,Left,Bottom,Right:Integer; Header,Borders:Boolean):string;
var R,C,I:Integer; Output:TAnsiStringBuilder; Value:string;
begin
  if (Top<0) or (Left<0) or (Bottom<Top) or (Right<Left) or
     (Bottom>=RowCount) or (Right>=Columns) then Exit('');
  Output:=TAnsiStringBuilder.Create;
  try
    Output.Append('\begin{tabular}{');
    for C:=Left to Right do begin if Borders then Output.Append('|'); Output.Append('l'); end;
    if Borders then Output.Append('|');
    Output.Append('}'+#10); if Borders then Output.Append('\hline'+#10);
    for R:=Top to Bottom do begin
      FindCell(R,Left,I);
      for C:=Left to Right do begin
        if C>Left then Output.Append(' & ');
        if (I>=Length(FRows[R])) or (FRows[R][I].Column<>C) then Continue;
        Value:=EscapeTeXText(FRows[R][I].Value); Inc(I);
        if Header and (R=Top) then Output.Append('\textbf{').Append(Value).Append('}')
        else Output.Append(Value);
      end;
      Output.Append(' \\'+#10);
      if Borders or (Header and (R=Top)) then Output.Append('\hline'+#10);
    end;
    Result:=Output.Append('\end{tabular}').ToString;
  finally Output.Free; end;
end;
function CellAddress(const Text:string; out Row,Column:Integer):Boolean;
var P,First:Integer; S:string;
begin
  Result:=False; Row:=0; Column:=0; S:=UpperCase(Trim(Text)); P:=1;
  if (P<=Length(S)) and (S[P]='$') then Inc(P);
  while (P<=Length(S)) and (S[P] in ['A'..'Z']) do begin
    Column:=Column*26+Ord(S[P])-Ord('A')+1; Inc(P); if Column>MaxColumns then Exit;
  end;
  if Column=0 then Exit; Dec(Column);
  if (P<=Length(S)) and (S[P]='$') then Inc(P);
  First:=P;
  while (P<=Length(S)) and (S[P] in ['0'..'9']) do begin
    Row:=Row*10+Ord(S[P])-Ord('0'); Inc(P); if Row>MaxRows then Exit;
  end;
  Result:=(P>First) and (P>Length(S)) and (Row>0);
  if Result then Dec(Row);
end;
function ColumnName(Column:Integer):string;
begin
  Result:=''; if Column<0 then Exit;
  repeat
    Result:=Chr(Ord('A')+Column mod 26)+Result; Column:=Column div 26-1;
  until Column<0;
end;
function DataRange(const Text:string; out Top,Left,Bottom,Right:Integer):Boolean;
var P:Integer;
begin
  P:=Pos(':',Text); if P=0 then begin Result:=CellAddress(Text,Top,Left); Bottom:=Top; Right:=Left; end
  else Result:=CellAddress(Copy(Text,1,P-1),Top,Left) and CellAddress(Copy(Text,P+1,MaxInt),Bottom,Right);
  Result:=Result and (Bottom>=Top) and (Right>=Left);
end;
procedure TDataWorkbook.Load(const FileName:string);
var Doc,Data,Relations:TXMLDocument; Node,Sheet,Row,CellNode,Entry:TDOMNode;
    Shared:TStringList; Table:TDataSheet; I,R,C,N:Integer;
    Ext,Text,Value,Target,ID:string; GZ:GZFile; Buffer:array[0..8191] of Byte;
  function NewSheet(const Name:string):TDataSheet;
  begin Result:=TDataSheet.Create; Result.Name:=Name; Add(Result); end;
  procedure ReadShared(Node:TDOMNode);
  var Child:TDOMNode;
  begin
    if XMLName(Node)='si' then begin Shared.Add(XMLContent(Node)); Exit; end;
    Child:=Node.FirstChild; while Child<>nil do begin ReadShared(Child); Child:=Child.NextSibling; end;
  end;
  procedure ReadODS(Node:TDOMNode);
  var Child,Cell:TDOMNode; RR,CC,Rep,RowRep:Integer; Key:string;
  begin
    Key:=XMLName(Node);
    if Key='table-row' then begin
      if Table=nil then Exit;
      RowRep:=EnsureRange(StrToIntDef(XMLAttr(Node,'number-rows-repeated'),1),1,MaxRows);
      C:=0; Cell:=Node.FirstChild;
      while Cell<>nil do begin
        if (XMLName(Cell)='table-cell') or (XMLName(Cell)='covered-table-cell') then begin
          Value:=XMLContent(Cell);
          if Value='' then Value:=XMLAttr(Cell,'value',XMLAttr(Cell,'string-value',
            XMLAttr(Cell,'date-value',XMLAttr(Cell,'time-value',XMLAttr(Cell,'boolean-value')))));
          Rep:=EnsureRange(StrToIntDef(XMLAttr(Cell,'number-columns-repeated'),1),1,MaxColumns);
          if Value<>'' then for RR:=0 to RowRep-1 do for CC:=0 to Rep-1 do Table.Put(R+RR,C+CC,Value);
          C:=Min(MaxColumns,C+Rep);
        end;
        Cell:=Cell.NextSibling;
      end;
      R:=Min(MaxRows,R+RowRep); Exit;
    end;
    if Key='table' then begin Table:=NewSheet(XMLAttr(Node,'name','Sheet')); R:=0; end;
    Child:=Node.FirstChild;
    while Child<>nil do begin ReadODS(Child); Child:=Child.NextSibling; end;
    if Key='table' then Table:=nil;
  end;
  procedure ReadDelimited(Separator:Char);
  var P,First:Integer; Quoted:Boolean; Token:string;
  begin
    R:=0; C:=0; P:=1;
    if Copy(Text,1,3)=#$EF#$BB#$BF then P:=4;
    while P<=Length(Text) do begin
      Quoted:=Text[P]='"'; if Quoted then Inc(P);
      First:=P; Token:='';
      while P<=Length(Text) do begin
        if Quoted then begin
          if Text[P]='"' then begin
            Token:=Token+Copy(Text,First,P-First); Inc(P);
            if (P<=Length(Text)) and (Text[P]='"') then begin First:=P; Inc(P); end
            else begin First:=P; Quoted:=False; end;
            Continue;
          end;
        end else if (Text[P]=Separator) or (Text[P] in [#10,#13]) then Break;
        Inc(P);
      end;
      if Quoted then raise Exception.Create('Unclosed CSV quote');
      Token:=Token+Copy(Text,First,P-First);
      if Pos(#13,Token)>0 then Token:=AdjustLineBreaks(Token,tlbsLF);
      Table.Put(R,C,Token);
      if P>Length(Text) then Break;
      if Text[P]=Separator then Inc(C)
      else begin
        if (Text[P]=#13) and (Copy(Text,P+1,1)=#10) then Inc(P);
        Inc(R); C:=0;
      end;
      Inc(P);
    end;
  end;
  procedure ReadExcelRows(Row:TDOMNode);
  var Address,Kind:string; NextRow,RowIndex,ColIndex:Integer;
  begin
    NextRow:=0;
    while Row<>nil do begin
      if XMLName(Row)='row' then begin
        R:=EnsureRange(StrToIntDef(XMLAttr(Row,'r'),NextRow+1),1,MaxRows+1)-1;
        C:=0; CellNode:=Row.FirstChild;
        while CellNode<>nil do begin
          if XMLName(CellNode)='c' then begin
            Address:=XMLAttr(CellNode,'r');
            if Address<>'' then begin
              if not CellAddress(Address,RowIndex,ColIndex) then begin CellNode:=CellNode.NextSibling; Continue; end;
              R:=RowIndex; C:=ColIndex;
            end;
            Kind:=XMLAttr(CellNode,'t'); Value:=XMLContent(XMLChild(CellNode,'v'));
            if Kind='s' then begin I:=StrToIntDef(Value,-1); if (I>=0) and (I<Shared.Count) then Value:=Shared[I]; end
            else if Kind='inlineStr' then Value:=XMLContent(XMLChild(CellNode,'is'))
            else if (Kind='b') and (Value<>'') then begin if Value='1' then Value:='TRUE' else Value:='FALSE'; end;
            Table.Put(R,C,Value); Inc(C);
          end;
          CellNode:=CellNode.NextSibling;
        end;
        NextRow:=R+1;
      end;
      Row:=Row.NextSibling;
    end;
  end;
  procedure ReadGnumeric(Node:TDOMNode);
  var Child,Cells:TDOMNode;
  begin
    if XMLName(Node)='Sheet' then begin
      Table:=NewSheet(XMLContent(XMLChild(Node,'Name'))); Cells:=XMLChild(Node,'Cells'); if Cells=nil then Exit;
      Child:=Cells.FirstChild;
      while Child<>nil do begin
        if XMLName(Child)='Cell' then Table.Put(StrToIntDef(XMLAttr(Child,'Row'),0),StrToIntDef(XMLAttr(Child,'Col'),0),XMLContent(Child));
        Child:=Child.NextSibling;
      end; Exit;
    end;
    Child:=Node.FirstChild; while Child<>nil do begin ReadGnumeric(Child); Child:=Child.NextSibling; end;
  end;
begin
  Clear; Table:=nil; OwnsObjects:=True; Ext:=LowerCase(ExtractFileExt(FileName)); Doc:=nil; Relations:=nil; Data:=nil;
  Shared:=TStringList.Create;
  try
    if Ext='.xlsx' then begin
      Text:=ArchiveText(FileName,'xl/sharedStrings.xml'); if Text<>'' then begin Doc:=ParseXMLText(Text); ReadShared(Doc.DocumentElement); FreeAndNil(Doc); Text:=''; end;
      Doc:=ParseXMLText(ArchiveText(FileName,'xl/workbook.xml')); Relations:=ParseXMLText(ArchiveText(FileName,'xl/_rels/workbook.xml.rels'));
      Node:=XMLChild(Doc.DocumentElement,'sheets'); if Node=nil then raise Exception.Create('Workbook has no sheets');
      Sheet:=Node.FirstChild;
      while Sheet<>nil do begin
        if XMLName(Sheet)='sheet' then begin
          ID:=XMLAttr(Sheet,'id'); Entry:=Relations.DocumentElement.FirstChild; Target:='';
          while Entry<>nil do begin if XMLAttr(Entry,'Id')=ID then Target:=XMLAttr(Entry,'Target'); Entry:=Entry.NextSibling; end;
          if Target<>'' then begin
            if Target[1]='/' then System.Delete(Target,1,1) else Target:='xl/'+Target;
            if Pos('..',Target)>0 then raise Exception.Create('Unsupported worksheet path');
            Data:=ParseXMLText(ArchiveText(FileName,Target)); Table:=NewSheet(XMLAttr(Sheet,'name','Sheet'));
            Row:=XMLChild(Data.DocumentElement,'sheetData'); if Row<>nil then ReadExcelRows(Row.FirstChild);
            FreeAndNil(Data);
          end;
        end; Sheet:=Sheet.NextSibling;
      end;
    end else if Ext='.ods' then begin Doc:=ParseXMLText(ArchiveText(FileName,'content.xml')); ReadODS(Doc.DocumentElement); end
    else if (Ext='.gnumeric') or (Ext='.xml') then begin
      if Ext='.gnumeric' then begin
        GZ:=gzopen(FileName,'rb'); if GZ=nil then raise Exception.Create('Cannot open Gnumeric workbook'); Text:='';
        try repeat N:=gzread(GZ,@Buffer[0],SizeOf(Buffer)); if N<0 then raise Exception.Create('Invalid compressed workbook');
          I:=Length(Text); if I+N>32*1024*1024 then raise Exception.Create('Workbook exceeds 32 MB');
          SetLength(Text,I+N); if N>0 then System.Move(Buffer[0],Text[I+1],N); until N=0;
        finally gzclose(GZ); end;
      end else Text:=ReadTeXSourceFile(FileName);
      Doc:=ParseXMLText(Text); ReadGnumeric(Doc.DocumentElement);
    end else if (Ext='.csv') or (Ext='.tsv') then begin
      Text:=ReadTeXSourceFile(FileName); Table:=NewSheet(ChangeFileExt(ExtractFileName(FileName),''));
      if Ext='.tsv' then ReadDelimited(#9) else ReadDelimited(',');
    end else raise Exception.Create('Choose XLSX, ODS, Gnumeric, CSV or TSV');
    if Count=0 then raise Exception.Create('No worksheets found');
  finally Data.Free; Relations.Free; Doc.Free; Shared.Free; end;
end;
end.
