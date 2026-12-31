unit DocumentFormats;
{ SPDX-License-Identifier: GPL-3.0-or-later }
{$mode objfpc}{$H+}{$codepage utf8}
interface
uses Classes, SysUtils;
function StandaloneTeX(const Body:string):string;
function WordToTeX(const FileName:string; out Report:string):string;
implementation
uses DOM, ArchiveXML, Math, TeXEditing;
function StandaloneTeX(const Body:string):string;
begin
  Result:='\documentclass[12pt]{article}'+#10;
  if puChinese in ScanPackageUses(Body) then Result:='% !TeX program = xelatex'+#10+Result+'\usepackage{ctex}'+#10;
  Result:=Result+'\usepackage[margin=1in]{geometry}'+#10+'\usepackage{amsmath,amssymb,graphicx,hyperref}'+#10+
    '\begin{document}'+#10+Body+#10+'\end{document}'+#10;
end;
function WordToTeX(const FileName:string; out Report:string):string;
var Doc:TXMLDocument; Body:TDOMNode; Skipped:Integer;
  function Enabled(Props:TDOMNode; const Key:string):Boolean;
  var Flag:TDOMNode; Value:string;
  begin
    Flag:=XMLChild(Props,Key); if Flag=nil then Exit(False);
    Value:=LowerCase(XMLAttr(Flag,'val'));
    Result:=(Value<>'0') and (Value<>'false') and (Value<>'off') and (Value<>'none');
  end;
  function Convert(Node:TDOMNode; InCell:Boolean=False):string; forward;
  function ConvertTable(Table:TDOMNode):string;
  var Row,Cell,Prop:TDOMNode; Count,Cols,Span:Integer; Text:string; Rows:TAnsiStringBuilder;
  begin
    Result:=''; Cols:=0; Prop:=XMLChild(Table,'tblGrid');
    if Prop<>nil then Prop:=Prop.FirstChild;
    while Prop<>nil do begin if XMLName(Prop)='gridCol' then Inc(Cols); Prop:=Prop.NextSibling; end;
    Rows:=TAnsiStringBuilder.Create;
    try
      Row:=Table.FirstChild;
      while Row<>nil do begin
        if XMLName(Row)='tr' then begin
          Cell:=Row.FirstChild; Count:=0;
          while Cell<>nil do begin
            if XMLName(Cell)='tc' then begin
              if Count>0 then Rows.Append(' & ');
              Prop:=XMLChild(XMLChild(Cell,'tcPr'),'gridSpan');
              Span:=Max(1,StrToIntDef(XMLAttr(Prop,'val'),1));
              if Span>1024-Count then raise Exception.Create('Word table exceeds 1,024 columns');
              Inc(Count,Span);
              Text:=Trim(Convert(Cell,True));
              if Pos(#10,Text)>0 then
                Text:='\shortstack[l]{'+StringReplace(Text,#10,'\\{}',[rfReplaceAll])+'}';
              if Span>1 then Text:='\multicolumn{'+IntToStr(Span)+'}{l}{'+Text+'}';
              Rows.Append(Text);
            end;
            Cell:=Cell.NextSibling;
          end;
          if Count>0 then Rows.Append(' \\'+#10);
          Cols:=Max(Count,Cols);
        end;
        Row:=Row.NextSibling;
      end;
      if Rows.Length>0 then Result:='\begin{tabular}{'+StringOfChar('l',Cols)+'}'+#10+
        Rows.ToString+'\end{tabular}'+#10+#10;
    finally Rows.Free; end;
  end;
  function Convert(Node:TDOMNode; InCell:Boolean):string;
  var Child,Props:TDOMNode; Name,Value,Command:string;
    procedure Style(const Flag,Format:string);
    begin
      if not Enabled(Props,Flag) or (Result='') then Exit;
      if InCell then Result:=StringReplace(Result,#10,'}'+#10+Format+'{',[rfReplaceAll]);
      Result:=Format+'{'+Result+'}';
    end;
  begin
    Result:=''; Name:=XMLName(Node);
    case Name of
      't':Exit(EscapeTeXText(XMLContent(Node)));
      'drawing','pict':begin Inc(Skipped); Exit; end;
      'tab':Exit('\quad ');
      'br','cr':if InCell then Exit(#10)
                else if XMLAttr(Node,'type')='page' then Exit('\newpage{}'+#10)
                else Exit('\leavevmode\newline{}'+#10);
      'noBreakHyphen':Exit('\mbox{-}');
      'softHyphen':Exit('\-');
      'pPr','rPr','tcPr','del','moveFrom':Exit;
      'tbl':Exit(ConvertTable(Node));
    end;
    Child:=Node.FirstChild;
    while Child<>nil do begin
      if Child.NodeType=ELEMENT_NODE then Result:=Result+Convert(Child,InCell);
      Child:=Child.NextSibling;
    end;
    if Name='r' then begin
      Props:=XMLChild(Node,'rPr');
      if Props<>nil then begin Style('b','\textbf'); Style('i','\textit'); Style('u','\underline'); end;
    end else if Name='p' then begin
      if InCell then Exit(Result+#10);
      Props:=XMLChild(Node,'pPr');
      Value:=LowerCase(XMLAttr(XMLChild(Props,'pStyle'),'val'));
      case Value of
        'heading1','heading 1':Command:='section';
        'heading2','heading 2':Command:='subsection';
        'heading3','heading 3':Command:='subsubsection';
        else Command:='';
      end;
      if Command<>'' then Result:='\'+Command+'{'+Trim(Result)+'}';
      Result:=Result+#10+#10;
    end;
  end;
begin
  Skipped:=0; Report:='Imported text, headings, font styles and tables.';
  Doc:=ParseXMLText(ArchiveText(FileName,'word/document.xml'));
  try Body:=XMLChild(Doc.DocumentElement,'body'); if Body=nil then raise Exception.Create('No Word document body');
    Result:=StandaloneTeX(Convert(Body));
    if Skipped>0 then Report:=Report+' Drawings omitted: '+IntToStr(Skipped)+'. Use Pandoc to extract media.';
  finally Doc.Free; end;
end;
end.
